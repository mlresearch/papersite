---
author: "Neil D. Lawrence"
created: "2026-12-25"
id: "000E"
last_updated: "2026-12-26"
status: "In Progress"
compressed: false
related_requirements: ["0003", "0005"]
related_cips: ["000C", "000D"]
tags:
- cip
- abstracts
- latex
- mathjax
- retrospective
- data-integrity
title: "Restore brace-stripped LaTeX in abstracts of volumes built before July 2018"
---

# CIP-000E: Restore brace-stripped LaTeX in abstracts of volumes built before July 2018

> **Note**: CIPs describe HOW to achieve requirements (WHAT).
> Use `related_requirements` to link to the requirements this CIP implements.

## Status

- [x] Proposed - Initial idea documented
- [x] Accepted - Approved, ready to start work
- [x] In Progress - Actively being implemented
- [ ] Implemented - Work complete, awaiting verification
- [ ] Closed - Verified and complete
- [ ] Rejected - Will not be implemented (add reason, use superseded_by if replaced)
- [ ] Deferred - Postponed (use blocked_by field to indicate blocker)

## Summary

Until `a8eb26d` (2018-07-04), `mlresearch.rb` converted abstracts with the
same `detex` used for titles, which decodes Greek letters and symbols and then
runs `LaTeX::Decode::Base.strip_braces`. Stripping braces breaks LaTeX math:
`(2k)^{-1}` was published as `(2k)^-1`, `\mathbb{R}^d` as `\mathbbR^d`, and
`\emph{sparse}` as `\emphsparse`. We propose a read-only survey and a gated,
per-volume restoration of affected abstracts from each volume's intake `.bib`,
piloted on `v65` (COLT 2017), that never overwrites post-publication edits.

## Motivation

The `v65` pilot found brace damage in 44 of 76 abstracts. MathJax renders
these wrongly or not at all, and the damaged text also flows into
`citeproc.yaml`, BibTeX, RIS and EndNote exports. Ninety-eight local volume
checkouts have every post dated before 2018-07-04 (`v1`–`v91` with gaps, and
`r0`–`r15`), so the same defect may affect several thousand abstracts.

This follows `data-integrity-over-convenience` (the published record should
match what authors submitted), `reproducible-auditable-pipeline` (each change
is derived by script from the intake `.bib`) and
`surgical-changes-preserve-history` (only `abstract` changes, and hand edits
survive).

## Detailed Description

### 1. Per-volume provenance and model validation gate

Volume provenance varies. Early volumes (`v1`–`v50`, `r*`) were largely
imported from the JMLR W&CP site rather than generated from a `.bib`, while
2016–2018 volumes were built by `papersite` from an intake `.bib` that is
still in Git history (for `v65`, `colt2017.bib` in `3ffd87a`).

For each volume the survey:

1. Locates the intake `.bib` in Git history (as in CIP-000D's
   `git_bib_blobs`) and the commit that first added `_posts/`.
2. Matches posts to `.bib` entries by first page (post ids were generated at
   publication and do not equal `.bib` keys).
3. Applies a model of the 2017 conversion (fold line wraps, normalize,
   accents, diacritics, punctuation, symbols, Greek, `strip_braces`,
   `normalize_C`) to each `.bib` abstract and compares it with the abstract
   **as first published**.

A volume is eligible for automatic restoration only if the model reproduces
the first-published abstracts (whitespace-normalized) for every matched
post. On `v65` the model reproduced all 76. A volume that fails this gate is
reported and left alone, because a mismatch means we do not understand how
its posts were produced.

### 2. Classifying current posts

For each matched post in an eligible volume, with `legacy` the first-published
abstract, `current` the abstract on `gh-pages` today, and `modern` the current
pipeline's `detex_abstract` of the `.bib` (braces kept, paragraphs kept):

- **Unaffected**: `current` equals the render-ready output of section 3.
  No change.
- **Markup only**: `current == modern`, but text-mode markup or braces
  still need converting. Restore.
- **Unedited damage**: `current == legacy != modern`. Restore.
- **Edits on the path**: `current` was hand-edited, and
  `d(legacy, current) + d(current, modern) == d(legacy, modern)` under
  insert/delete (LCS) distance. Every hand edit moves towards the `.bib`
  text, so restoring loses none of them. Restore.
- **Divergent edits**: anything else. Leave unchanged and report. On `v65`
  these were imperfect hand reconstructions (for example `\sqrt{L_⋆}K` where
  the `.bib` has `\sqrt{L_\star K \ln N}`) and deliberate removals of markup
  that does not render (`\emph`, `\textit`, undefined author macros such as
  `\x{}` and `\R`). Each needs a human decision.

### 3. Render-ready output

The current pipeline keeps text-mode LaTeX, which MathJax does not process
outside math delimiters. Before writing, the restorer protects math segments
(`$…$`, `$$…$$`, `\(…\)`, `\[…\]`) and converts text-mode markup to HTML:

| LaTeX | HTML |
|---|---|
| `\emph{x}`, `\textit{x}`, `{\em x}`, `{\it x}`, `{\sl x}` | `<em>x</em>` |
| `\textbf{x}`, `{\bf x}` | `<strong>x</strong>` |
| `\textsc{x}` | `<span style="font-variant: small-caps;">x</span>` |
| `\underline{x}` | `<u>x</u>` |
| `\begin{itemize} \item …` | `<ul><li>…</li></ul>` |
| `\begin{enumerate} \item …` | `<ol><li>…</li></ol>` |
| `\item [(a)] …` (every item labelled) | `<ol style="list-style-type: none;"><li>(a) …</li></ol>` |
| `\/` | removed |
| `Lov{á}sz`, `\]{samples}` (grouping or case-protection braces) | removed (`\{`, `\}` kept) |

If any LaTeX command remains outside math after conversion, the post is
skipped and reported. Undefined macros inside math (for example `\pmo` in
`v65` `bafna17a`) are reported but not changed, since they are already broken
on the live page and fixing them needs the author's macro definitions.

### 4. Writing

Writes reuse CIP-000D's `rewrite_post_abstract`: only the top-level
`abstract` key is replaced, and the post is re-parsed to confirm every other
key is unchanged. Changed posts must pass `pmlint posts --check`. Each volume
is committed separately on `gh-pages` with a message that names the intake
`.bib` and the counts per class.

### 5. Theme follow-up

`_includes/paper_open_graph_meta.html` emits `page.abstract` without
`strip_html`, so restored HTML markup would appear as literal tags in link
previews. Add `strip_html` before `normalize_whitespace` there, as
`paper_twitter_meta.html` already does via `markdownify | strip_html`.

BibTeX exports (`_includes/bibtex_entry` and volume `bibliography.bib`)
dumped the published `abstract` unchanged, so restored HTML also appeared
in BibTeX. Convert the known tags back to LaTeX for BibTeX only:
`<em>` to `\emph`, `<i>` to `\textit`, `<strong>` to `\textbf`,
small-caps `<span>` to `\textsc`, `<u>` to `\underline`, and
`<ul>`/`<ol>`/`<li>` to `itemize`/`enumerate`/`\item`. Leave math
alone, and leave RIS, EndNote, HTML and `citeproc.yaml` on the published
abstract.

## Implementation Plan

1. **Pilot (`v65`)**: done ahead of acceptance as a proof of method; see
   Implementation Status. The pilot scripts become the basis of the tool.
2. **Tool**: add `lib/restore_abstract_braces.rb` with a read-only
   `--fleet-survey ROOT` mode and a per-volume `-d VOL_DIR [--fix]` mode,
   sharing helpers with `lib/restore_abstract_paragraphs.rb`, plus unit tests
   for the legacy model, the path test, and the HTML conversion.
3. **Survey**: run read-only across the volumes whose `_posts/` were first
   committed before 2018-07-04 (82; the `r*` reissues carry older post dates
   but were built from 2021 with the current pipeline) and record, per
   volume, whether an intake `.bib` exists, whether it passes the model
   validation gate, and counts per class.
4. **Review**: present the survey and decide which volumes proceed; queue
   divergent posts for manual review.
5. **Apply**: restore eligible volumes in batches, run `pmlint posts --check`,
   push, and spot-check rendered pages after Pages rebuilds.
6. **Theme**: add `strip_html` to the Open Graph description, and convert
   restored HTML back to LaTeX in BibTeX exports.

## Backward Compatibility

Only `abstract` values change, and only where the published text is the
damaged 2017 output or a hand edit that the `.bib` text subsumes. Restored
abstracts use LaTeX commands (`\beta`) rather than the Unicode that the 2017
pipeline produced (`β`) inside math; MathJax renders both. Abstracts that
gain HTML markup still carry it into `citeproc.yaml`, RIS and EndNote, as
existing volumes with `<ul>` or `<br>` in abstracts already do. BibTeX
exports rewrite the known tags back to LaTeX.

## Testing Strategy

- Unit tests for the 2017 model against fixture entries, the LCS path test,
  and the text-mode-to-HTML conversion (including math protection and the
  leftover-command refusal).
- The model validation gate is itself a test, run per volume against the
  first-published posts.
- `pmlint posts --check` on every changed post, and rendered-page checks for
  no unbraced commands outside math after rebuild.

## Related Requirements

- [REQ-0003](../requirements/req0003_bibtex-validation-prevents-pipeline-failures.md):
  published output should reflect validated intake data.
- [REQ-0005](../requirements/req0005_post-yaml-edits-validated.md): edits to
  `_posts` YAML are validated.

## Implementation Status

- [x] `v65` pilot: read-only audit of 76 posts against `colt2017.bib`
      (`3ffd87a`); 2017 model reproduced all 76 first-published abstracts;
      31 posts restored on `gh-pages` (`4f27da7`: 18 unedited, 13 hand-edited
      on the path); 32 unaffected. Of the 13 divergent posts, `david17a`
      and `locatelli andrea17a` were reviewed individually and restored
      (`c74701e`, labelled lists kept as `<ol style="list-style-type: none;">`
      with the authors' labels); the other 11 were reviewed one by one and
      restored (`04f9aa5`), with undefined author macros `\x` and `\R`
      replaced. All 44 damaged `v65` abstracts are restored. Review showed
      that hand repairs often placed braces wrongly (`\sqrt{k}T` for
      `\sqrt{kT}`), so in the fleet pass divergent edits should default to
      the `.bib` text after review rather than be skipped.
- [x] `lib/restore_abstract_braces.rb` with tests
      (`test/test_restore_abstract_braces.rb`, 20 tests). Run on `v65` as it
      stood before the pilot, it reproduces the pilot classification (31
      unaffected plus the `kale17a` preface, 18 unedited, 13 on the path, 13
      divergent) and, with the reviewed divergent posts accepted, writes
      output identical to the pilot for 73 of 76 posts. The other three
      (`andoni17a`, `chen17b`, `gamarnik17a`) showed literal text-mode braces
      that the pilot left; brace removal was added to section 3 and they were
      fixed in `v65` `3731b56`.
- [x] Read-only survey across the 82 candidate volumes
      ([report](cip000E/brace-survey-2026-12-25.txt)): 18 eligible, 6 fail
      the model validation gate (`v29`, `v75`, `v80`, `v81`, `v83`, `v90`;
      left alone), 58 have no intake `.bib` with abstracts. Eligible volumes
      hold 45 automatic restorations (44 unedited, 1 on the path), 80
      divergent posts for review and 1 blocked post (`v54` `wang17e`,
      `\underline`). The `v65` divergent pair are the pilot's macro
      replacements, which the survey runs without `--macros`.
- [x] Reviewed, gated restoration across eligible volumes. Automatic
      restorations and divergent reviews landed as one PR per volume.
      Posts whose current text was better than the `.bib` were left
      unchanged (`v71` ligature repairs, eight `v54` posts, `v62`
      `bueno17a`, five `v70` posts, five `v76` posts). After theme
      rebuilds, live BibTeX on `v54`, `v65`, `v70` and `v76` has LaTeX
      (`\emph`, `\textbf`, `\textsc`, `\underline`, `\textit`, lists)
      rather than HTML, and `og:description` is plain text.
- [x] Open Graph `strip_html` in `jekyll-theme`
      ([#2](https://github.com/mlresearch/jekyll-theme/pull/2), `3891bd5`).
- [x] BibTeX HTML-to-LaTeX conversion in `jekyll-theme`
      ([#3](https://github.com/mlresearch/jekyll-theme/pull/3), `6c77f13`).
- [x] `v247` `cohen24b` and `esposito24a` list environments
      ([v247 #14](https://github.com/mlresearch/v247/pull/14), `0318504`).
      Live pages render `<em>`/`<ul>` and `<ol>`; BibTeX has `\emph`,
      `\begin{itemize}` and `\begin{enumerate}`; `og:description` is
      plain text.
- [x] Fleet Pages rebuild after jekyll-theme `#3` (`6c77f13`). Volumes
      load `remote_theme` from the default branch, so published BibTeX
      and Open Graph pick up the conversion only at the next Pages
      build. Rebuilt every volume with a legacy Pages site, including
      `v349`, `v358` and `v359`, which are live but absent from
      `proceedings.yaml`. Live scans of the restored volumes, `v80`,
      `v202`, `v247` and `v349` find LaTeX in BibTeX and plain-text
      `og:description`. `v1` still serves the previous theme: its Pages
      site deploys from a GitHub Actions workflow, and a rebuild on
      2026-12-26 failed because the workflow pins Ruby `3.2.2` on
      `ubuntu-26.04`. Live `v1/archambeau07a` BibTeX still contains
      `<em>`.

## References

- `papersite` `a8eb26d` (2018-07-04): "Update mlresearch.rb for improved
  abstracts", introducing `detex_abstract` without `strip_braces`
- `latex-decode` `LaTeX::Decode::Base.strip_braces`
- Backlog: [2026-12-25_v65-abstract-brace-stripping](../backlog/bugs/2026-12-25_v65-abstract-brace-stripping.md)
- [CIP-000D](cip000D.md) (paragraph restoration and `rewrite_post_abstract`)
