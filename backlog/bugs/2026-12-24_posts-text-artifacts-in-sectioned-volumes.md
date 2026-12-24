---
id: "2026-12-24_posts-text-artifacts-in-sectioned-volumes"
title: "19 older volumes still fail pmlint posts on PDF-extraction text artifacts"
status: "Completed"
priority: "Low"
created: "2026-12-24"
last_updated: "2026-12-24"
category: "bugs"
related_cips: ["000C"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- bugs
- gh-pages
- pmlint
- text-artifacts
---

# Task: 19 older volumes still fail pmlint posts on PDF-extraction text artifacts

## Description

After the section fix (`2026-12-24_posts-missing-section-misgrouped`), the 45
volumes have no section errors, but 19 still fail `pmlint posts --check` on
other artifacts that predate the check: mostly PDF wrap hyphens, plus two
ligatures, one `\$`, one `\\`, and an author/`bibtex_author` mismatch in v101
and v294.

Affected volumes: v2, v10, v13, v15, v22 (14 posts), v23, v24, v29, v31, v39,
v43, v45, v49, v53, v63, v101, v189, v291, v294.

## Acceptance Criteria

- [x] `pmlint posts --check` passes on each of the 19 volumes
- [x] Each fix is made by a repeatable step (`pmlint posts --fix`, or a script
  committed to papersite), not a hand edit of generated text
- [x] Wrap-hyphen fixes are reviewed by a person, since a hyphen may be genuine
- [x] The v101 and v294 author/`bibtex_author` mismatches are resolved against
  the PDF title page

## Implementation Notes

- Work one volume per commit on `gh-pages`, using a detached worktree and
  surgical staging.
- The suspended-hyphen skip (`first- or second-order`) is already in
  `PdfWrapHyphens`, so those are not counted among the failures.
- Corrections to published text change what the site serves, so spot-check the
  live page after each Pages build.

## Related

- Task: `backlog/bugs/2026-12-24_posts-missing-section-misgrouped.md`
- Check: `lib/check_posts.rb`, `lib/pdf_wrap_hyphens.rb`
- Corrections: `fleet/corrections/posts-text-artifacts.yml`,
  `lib/apply_post_corrections.rb`
- PR: https://github.com/mlresearch/papersite/pull/11

## Progress Updates

### 2026-12-24

Task created from the open items in the section task.

### 2026-12-24 (fixes)

All 19 volumes pass `pmlint posts --check`. Each volume was fixed by
`lib/apply_post_corrections.rb --fix` (entries in
`fleet/corrections/posts-text-artifacts.yml`, each checked against the PDF)
followed by `pmlint posts --fix`. Every join was reviewed in the diff before
pushing, one commit per volume on `gh-pages`.

Tooling changes made while reviewing:

- `\$` before a digit is currency, which MathJax (`processEscapes`) shows as
  `$`; it is no longer flagged (this alone cleared v2).
- The cross-line wrap pattern no longer joins a value ending in `-` with a
  following YAML key: it had turned v29's `given: Karim Abou-` and
  `family:` into one line.
- `community`, `field` and `market` were added to `compound_right`, so
  `cross-community`, `mean-field` and `high-market` keep their hyphens.

| Volume | Fix | Commit |
|--------|-----|--------|
| v2 | none needed after the currency `\$` check fix | — |
| v10 | `sciences- statistics` (typed dash, as in the PDF) → em dash | `e394750` |
| v13 | `envi- ronment` → `environment` | `127e60d` |
| v15 | `cross- community` → `cross-community` | `c25179a` |
| v22 | wrap hyphens in 14 posts (pilot) | `811e47d` |
| v23 | `n- dimensional` → `n-dimensional` | `dfe3367` |
| v24 | three joins: representation, optimization, aggregation | `d256ef7` |
| v29 | `real- world` → `real-world`; `real- word` (typo in the PDF) → `real-world`; family name `Abou-Moustafa` | `3a0feca` |
| v31 | `un- seen` → `unseen` | `5b61267` |
| v39 | `bi-concave`, `PSMC-based` kept hyphenated | `376c886` |
| v43 | `mono- tonic` → `monotonic` | `d525480` |
| v45 | doubled backslashes in `Kotlowski15` maths | `458bea9` |
| v49 | `w-w^*` (maths), `upper-confidence`, `initialization` | `7825c2f` |
| v53 | `de- ployed` → `deployed` | `13e19a4` |
| v63 | `unprece- dented` → `unprecedented`; ligature `ﬁ` → `fi` | `2b094bc` |
| v101 | already passing by the time of this run | — |
| v189 | ligature `ﬀ` → `ff` in title; `frame- work` → `framework` | `805bc69` |
| v291 | `mean- field` → `mean-field` | `6bf86f6` |
| v294 | `bibtex_author` had comma-separated names; now three `and`-joined authors, matching the PDF | `c9c1411` |

Still open, outside this task:

- Mojibake in abstracts: v24 `vlachos12a` (`DaumÃ©`) and v27 `acharya12a`
  (`naı̈vely`).
- The v189 title contains a literal `\r`.
- The v294 slug `eduardo-sanchez-karhunen25a` does not follow the usual
  `surnameYYx` pattern; it was left unchanged to keep its URL.
- The closing fleet scan confirms all 19 pass, but 135 of 329 volumes still
  fail `pmlint posts` on other artifacts, mostly wrap hyphens.

### 2026-12-24 (small follow-ups)

- v189's "literal `\r`" was not one title. Its bib had CRLF line endings, and
  `BibTeX.parse` keeps the CR, so 1,511 `\r` escapes sat in 83 posts' titles,
  abstracts and container titles. `check_posts` had exempted CR, so none were
  flagged. Now `mlresearch.rb` normalises CRLF at intake, `check_posts` flags
  CR in parsed values, and `pmlint posts --fix` removes the escapes, writing
  only when a re-parse shows the CRs are the sole change. v189 fixed in
  `66a1521`; the diff was confirmed to remove nothing but the escapes.
- v24 `vlachos12a` (`DaumÃ©` → `Daumé`, `4c8d0f3`) and v27 `acharya12a`
  (`naı̈vely` → `naïvely`, `005ecaf`), from
  `fleet/corrections/posts-text-artifacts.yml`.

For the fleet-wide task: 23 more volumes carry `\r` escapes (v58, v60, v73,
v83, v87, v95, v96, v98, v105, v118, v129, v138, v160, v172, v184, v203, v204,
v223, v245, v260, v294, v295, v307) and now fail `pmlint posts`; `--fix`
handles them. Mojibake of the `Ã©` and `ı̈` kind appears on about 120 lines in
35 volumes and has no check yet.
