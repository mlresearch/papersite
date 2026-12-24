---
id: "2026-12-24_fleet-pmlint-posts-failures"
title: "146 published volumes fail pmlint posts"
status: "Completed"
priority: "Medium"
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

# Task: 146 published volumes fail pmlint posts

## Description

A fleet scan (`bin/scan_posts_fleet.sh --details`, 329 volumes) finds 146
volumes failing `pmlint posts --check` with 1,415 issues:

| Category | Issues | Fix |
|----------|--------|-----|
| PDF wrap hyphens | 671 | `pmlint posts --fix`, reviewed per batch |
| Carriage returns (`\r` from CRLF bibs) | 405 | `pmlint posts --fix`, verified CR-only |
| Name mismatches (lines) | 228 | `lib/restore_name_prefixes.rb`, then corrections |
| PDF ligatures | 78 | `pmlint posts --fix` |
| Escapes (`\\`, `\{`) | 33 | corrections entries |

Mojibake (`Ã©`, `ı̈`) on about 120 lines in 35 volumes is not yet checked.

## Acceptance Criteria

- [x] `pmlint posts --check` passes on every published volume, or the
  remaining failures are listed here with a reason
- [x] Every fix is a repeatable step: `pmlint posts --fix`,
  `restore_name_prefixes.rb`, or an entry in `fleet/corrections/`
- [x] Doubtful wrap-hyphen decisions and name corrections are checked against
  the PDF and approved by a person before pushing
- [x] Mojibake is detected by `pmlint posts` and intake, and corrected

## Implementation Notes

- One commit per volume and fix type on `gh-pages`, using detached worktrees.
- `lib/wrap_hyphen_review.rb` lists every decision `--fix` would make; rows
  marked doubtful are checked against the PDF text.
- Keep decisions that generalise go into `lib/pdf_wrap_hyphens.yml` with a
  test; one-off text goes into `fleet/corrections/posts-text-artifacts.yml`.

## Related

- CIP: 000C
- Previous task: `backlog/bugs/2026-12-24_posts-text-artifacts-in-sectioned-volumes.md`
- Tooling PR: https://github.com/mlresearch/papersite/pull/14

## Progress Updates

### 2026-12-24

Task created from the fleet scan; review tooling in PR #14.

Carriage returns: 26 volumes pushed with `tidy_posts --only cr` (r15, v105,
v118, v129, v138, v160, v172, v184, v203, v204, v223, v245, v260, v294, v295,
v307, v42, v58, v60, v73, v77, v83, v87, v95, v96, v98). Two needed
corrections: r15 northcutt17a (`$\rho$0`, an undoubled TeX backslash) and v73
halloran17a, whose abstract was stored as `!binary` because of the CRs. No
other `!binary` field in the fleet contains a CR.

Ligatures: 15 volumes pushed with `tidy_posts --only lig` (v119, v129, v130,
v157, v180, v193, v242, v245, v32, v46, v5, v51, v66, v86, v97).

Wrap hyphens: 104 volumes pushed with corrections then `pmlint posts --fix`;
0 wrap issues remain. Doubtful rows were checked against the PDFs; 15
one-off corrections approved, the rest accepted. Classifier changes (dash
before function word is left for review, `as` only as "as well as") are in
`lib/pdf_wrap_hyphens.rb` with tests.

Escapes: 43 approved corrections in 14 volumes (v115, v119, v132, v134, v180,
v217, v235, v258, v267, v278, v286, v298, v304, v75). v304 `\textit`/`{\em}`
became `<em>`, `\textcolor{red}{...}` plain text; v119 schaefer20a's abstract
is re-emitted single-quoted. LaTeX row breaks inside array/matrix
environments are no longer reported (r4 dash03a). `apply_post_corrections`
now refuses any correction that stops the front matter parsing.

Names: 77 dropped prefixes restored in 16 volumes with
`restore_name_prefixes.rb`; 47 PDF-checked corrections in 16 volumes (typos,
leaked pages/affiliations, swapped given/family, lower-case bib names, the
v97 lange19a order, braces on v356 Burmese single names). `check_posts` now
accepts a BibTeX suffix carried in the YAML family (Matsen IV). 0 name
mismatches remain in those volumes.

Mojibake: no `Ã©`-style misreads remained. The new check found 134 lines with
a dotless i plus a combining accent (`ı́`, from TeX `\'{\i}`), mostly in
author names. These are composed by `tidy_posts --only dotless` (36 volumes),
and the diff is checked to change nothing else. Ten PDF-checked corrections
cover U+FFFD in v121 and v179 (seven lost `’`/`–`) and Latin-1 no-break
spaces in v18.

Closeout: `bin/scan_posts_fleet.sh --fetch` showed that a bare
`fetch origin gh-pages` leaves `origin/gh-pages` stale in single-branch
clones; the scan now fetches with an explicit refspec. That scan found five
last volumes. In v134 and v278 the titles kept the `\{` that the
`tex_title` correction removed. In v139 and v246 the `bibtex_author` did not
parse (a missing "and", and `Bj\{o}ru`). The v73 wrap hyphens had been
hidden behind its CRs. All five are fixed, and 329/329 volumes now pass. Live
pages were spot-checked for v105, v80, v130, v304, v121, v134 and v18.
