---
author: "Neil D. Lawrence"
created: "2026-12-26"
id: "000F"
last_updated: "2026-12-29"
status: "Implemented"
compressed: false
related_requirements: ["0003", "0005"]
related_cips: ["000C", "000E"]
tags:
- cip
- abstracts
- latex
- braces
- data-integrity
- retrospective
title: "Remove leftover TeX grouping braces from published abstracts and stop the pipeline emitting them"
---

# CIP-000F: Remove leftover TeX grouping braces from published abstracts and stop the pipeline emitting them

> **Note**: CIPs describe HOW to achieve requirements (WHAT).
> Use `related_requirements` to link to the requirements this CIP implements.

## Status

- [x] Proposed - Initial idea documented
- [x] Accepted - Approved, ready to start work
- [x] In Progress - Actively being implemented
- [x] Implemented - Work complete, awaiting verification
- [ ] Closed - Verified and complete
- [ ] Rejected - Will not be implemented (add reason, use superseded_by if replaced)
- [ ] Deferred - Postponed (use blocked_by field to indicate blocker)

## Summary

`detex_abstract` decodes LaTeX accents and then keeps every remaining brace so
that math such as `$x^{2}$` survives. Grouping braces that existed only to
apply an accent remain as well, so `Kre{\u{\i}}n` is published as `Kre{ı̆}n`
and `Poincar{\'e}` as `Poincar{é}`. HTML pages print those braces. This CIP
unwraps leftover grouping braces outside math, composes a dotless i that still
carries a combining accent, repairs published `_posts`, and adds a `pmlint`
gate so the same residue cannot land again.

## Motivation

Live `v80/oglic18a` shows the split outcome of two earlier repairs. The title
went through `detex`, which strips braces, and now reads `Kreĭn`. The abstract
kept its grouping braces. [CIP-000C](cip000C.md) then composed the dotless-i
accent in [v80 `40e1f0e`](https://github.com/mlresearch/v80/commit/40e1f0ee7ba77eadd08ea208078e4d881eda1e1f),
so the abstract now reads `Kre{ĭ}n`. The letter is right and the braces are
still visible.

The same residue is current pipeline output. Live `v247/qin24a` shows
`Poincar{é}`. [CIP-000E](cip000E.md) already removed this class of leftover on
restored volumes: `v65` `Cand{è}s` and `Lov{á}sz` were cleaned because the
restore step unwraps `{` `}` outside math. Volumes that failed the CIP-000E
model gate, including `v80`, and volumes built after 2018-07-04 never went
through that step.

Until `detex_abstract` unwraps those braces, every new volume can publish the
same literal grouping.

## Detailed Description

### How the residue is produced

The intake abstract for `oglic18a` is `Kre{\u{\i}}n`. Decode turns `\u{\i}`
into U+0131 DOTLESS I plus U+0306 COMBINING BREVE and leaves the outer braces,
giving `Kre{ı̆}n`. Unicode NFC does not compose that pair to `ĭ`, because `ĭ`
decomposes to ordinary `i` plus breve. Current `detex_abstract` therefore still
emits `Kre{ı̆}n` from the same BibTeX.

On 3 July 2018 the `v80` post already had `Kre{ı̆}n`. On 4 July the fleet
stripped braces and then put them back so math would survive. That restore
brought the text-mode grouping braces back with the math braces. HTML does not
treat `{ĭ}` as TeX grouping.

`{\'e}` and `{\"o}` follow the same path: decode produces `{é}` and `{ö}`.
`tex_title` may keep TeX grouping such as `{K}re{ĭ}n`. Display `title` goes
through `detex` and is already unwrapped.

### What this CIP changes

Work stays on the published `abstract` field and on the birth-path conversion
that writes it. Shared `abstract` values are not overwritten by a second
theme-side rewrite. Math spans, including `$...$`, `$$...$$`, `\(...\)` and
`\[...\]`, keep their braces. Escaped `\{` and `\}` stay escaped.

The conversion after accent decode is:

1. Compose a dotless i followed by combining accents, using the existing
   `TextFieldArtifacts.fix_dotless_i` rule (`ı` + accent → `i` + accent, then
   NFC).
2. Protect math spans, escaped braces, undelimited `^{...}` / `_{...}`, and
   command-argument groups such as `\emph{high}` and `{\em high}`.
3. Unwrap `{X}` when `X` is a single non-ASCII letter, including combining
   marks. ASCII groups such as `SQRT{T}` and `{K}` stay braced.
4. Restore the protected spans, then NFC the result.

This CIP does not convert `\emph`, `{\em}` or list environments to HTML.
Those current-pipeline leftovers stay out of scope.

A blind strip of every remaining brace outside math is unsafe. The first
fleet scan flagged 723 posts, including sets such as `{0,1}`, dash groups
such as `{—}`, abbreviation groups such as `{LLM}`, and undelimited math
such as `n^{2}` and `SQRT{T}`. The repair therefore unwraps only the
decoded-letter grouping named in the live examples.

### Birth path and gates

`MLResearch.detex_abstract` is the write path for new volumes. After the
existing decode and `normalize_C`, it runs the unwrap above. Titles stay on
`detex`. `pmlint posts --check` flags leftover `{X}` grouping around a single
decoded non-ASCII letter in `abstract`. The intake volume check converts each
`.bib` abstract through the same published form and flags that residue.
Uncomposed dotless-i accents remain on the existing text-artifact check. A
published correction or a new volume then fails closed.

### Retrospective repair

A read-only fleet survey counts published abstracts that still contain
unescaped grouping braces outside math, and any remaining uncomposed
dotless-i accents. The survey reports volume, post id, and a short snippet.
It does not need the intake `.bib`, because the letters are already decoded.

`--fix` rewrites only `abstract`, through
`AbstractParagraphRestorer.rewrite_post_abstract`, and only when the unwrap
changes that field and leaves math spans byte-identical. One pull request per
volume targets `gh-pages`. After merge, the volume is rebuilt so HTML and
BibTeX pick up `Kreĭn` and `Poincaré`. BibTeX conversion in the theme already
leaves plain Unicode letters unchanged.

CIP-000E remains the record for pre-July-2018 math-brace restoration. This CIP
does not reopen the six volumes that failed that model gate except to unwrap
leftover text-mode grouping braces in their current abstracts.

## Implementation Plan

1. **Tool**:
   - Add a shared unwrap helper used by `detex_abstract` and the retrospective
     tool.
   - Compose dotless-i accents on that path.
   - Add unit tests for `Kre{\u{\i}}n`, `Poincar{\'e}`, `Nystr{\"o}m`,
     `Cand{\`e}s`, math `$x^{2}$`, and escaped `\{` `\}`.
2. **Gates**:
   - Flag leftover abstract grouping braces and uncomposed dotless-i in
     `pmlint posts` and the matching intake text-artifact check.
   - Add fixtures that fail before the fix and pass after it.
3. **Survey**:
   - Run the read-only fleet survey and record counts per volume.
4. **Apply**:
   - After review of the survey, repair volumes in batches, run
     `pmlint posts --check`, and open one `gh-pages` pull request per volume.
   - Rebuild Pages and spot-check live HTML and BibTeX, starting with
     `v80/oglic18a`, `v80/nickel18a`, `v80/shi18a` and `v247/qin24a`.

## Backward Compatibility

Published HTML abstracts lose visible grouping braces around already-decoded
letters. Math rendering is unchanged when math spans are preserved. BibTeX,
RIS, EndNote and `citeproc.yaml` receive the unwrapped abstract on the next
Pages build. `tex_title` keeps TeX grouping. No post id, URL or PDF path
changes.

## Testing Strategy

- Unit tests for the unwrap helper, including math protection, escaped braces,
  and dotless-i composition.
- `detex_abstract` tests that `Kre{\u{\i}}n` becomes `Kreĭn` and
  `Poincar{\'e}` becomes `Poincaré`, while `$x^{2}$` is unchanged.
- `pmlint posts --check` fails on a fixture whose abstract still contains
  `Kre{ĭ}n`.
- After each volume repair, `pmlint posts --check` passes on every changed
  post.
- Live checks on the four named papers confirm the HTML abstract and BibTeX
  no longer show the grouping braces.

## Related Requirements

- [REQ-0003](../requirements/req0003_bibtex-validation-prevents-pipeline-failures.md):
  published output should reflect validated intake data.
- [REQ-0005](../requirements/req0005_post-yaml-edits-validated.md): edits to
  `_posts` YAML are validated.

## Implementation Status

- [x] Shared unwrap helper and unit tests
- [x] `detex_abstract` composes dotless-i and unwraps grouping braces
- [x] `pmlint` gates for leftover abstract braces and uncomposed dotless-i
- [x] Read-only fleet survey
- [x] Reviewed fleet repair, Pages rebuilds, and live checks
- [x] Volumes missed by the survey because they had no local clone

### Fleet survey (read-only, 2026-12-26)

Scanned 334 local `v*` / `r*` checkouts from `origin/gh-pages` or `gh-pages`.
328 volumes had published posts. Six had no `gh-pages`: `v324`, `v338`,
`v342`, `v345`, `v346`, `v347`.

115 posts in 35 volumes still have a single non-ASCII letter inside grouping
braces. None were blocked by a math-span change. Named checks are in the
list: `v80/oglic18a`, `v80/nickel18a`, `v80/shi18a`, `v247/qin24a`,
`v247/liu24b`.

| Volume | Leftover posts | Posts |
|---|---|---|
| r8 | 1 | 88 |
| r10 | 1 | 95 |
| r12 | 1 | 95 |
| r15 | 3 | 87 |
| r16 | 1 | 104 |
| v75 | 3 | 94 |
| v80 | 5 | 621 |
| v89 | 1 | 360 |
| v97 | 4 | 773 |
| v119 | 2 | 1084 |
| v125 | 1 | 126 |
| v134 | 1 | 141 |
| v138 | 1 | 59 |
| v139 | 9 | 1183 |
| v151 | 1 | 492 |
| v162 | 7 | 1233 |
| v178 | 1 | 163 |
| v180 | 2 | 230 |
| v198 | 1 | 57 |
| v206 | 1 | 496 |
| v215 | 2 | 43 |
| v238 | 2 | 547 |
| v247 | 3 | 170 |
| v258 | 14 | 583 |
| v267 | 4 | 3330 |
| v291 | 4 | 182 |
| v300 | 17 | 588 |
| v301 | 2 | 110 |
| v306 | 7 | 6552 |
| v313 | 1 | 69 |
| v315 | 3 | 221 |
| v336 | 2 | 197 |
| v337 | 1 | 330 |
| v343 | 1 | 47 |
| v362 | 5 | 22 |

Review kept five posts for settlement from the published PDFs rather than
from automatic unwrap:

- `r8/liu10a`: `naïve`
- `r15/seita17a`: first-paper abstract ending `speedups over previous work.`
- `r15/xu17a`: first-paper abstract ending `inherent geometry of the problem.`
- `v267/soleymani25a`: `Díaz`, keeping `<em>exact</em>`
- `v306/zhong26l`: `DropoutTS` and `plugin`

The other 110 posts unwrap automatically. Dash groups, abbreviation groups,
sets and leftover LaTeX such as `Nystr\"{}om` stay outside this unwrap.

### Fleet repair, Pages rebuilds, and live checks (2026-12-26)

The five settled abstracts landed first:

- [r8 #4](https://github.com/mlresearch/r8/pull/4)
- [r15 #3](https://github.com/mlresearch/r15/pull/3)
- [v267 #9](https://github.com/mlresearch/v267/pull/9)
- [v306 #15](https://github.com/mlresearch/v306/pull/15)

The remaining unwraps landed as one `gh-pages` pull request per volume.
Changed posts passed `pmlint posts --check`:

- [r10 #2](https://github.com/mlresearch/r10/pull/2),
  [r12 #3](https://github.com/mlresearch/r12/pull/3),
  [r15 #4](https://github.com/mlresearch/r15/pull/4),
  [r16 #4](https://github.com/mlresearch/r16/pull/4)
- [v75 #2](https://github.com/mlresearch/v75/pull/2),
  [v80 #22](https://github.com/mlresearch/v80/pull/22),
  [v89 #14](https://github.com/mlresearch/v89/pull/14),
  [v97 #28](https://github.com/mlresearch/v97/pull/28),
  [v119 #14](https://github.com/mlresearch/v119/pull/14)
- [v125 #4](https://github.com/mlresearch/v125/pull/4),
  [v134 #11](https://github.com/mlresearch/v134/pull/11),
  [v138 #3](https://github.com/mlresearch/v138/pull/3),
  [v139 #26](https://github.com/mlresearch/v139/pull/26),
  [v151 #15](https://github.com/mlresearch/v151/pull/15)
- [v162 #39](https://github.com/mlresearch/v162/pull/39),
  [v178 #10](https://github.com/mlresearch/v178/pull/10),
  [v180 #5](https://github.com/mlresearch/v180/pull/5),
  [v198 #5](https://github.com/mlresearch/v198/pull/5),
  [v206 #10](https://github.com/mlresearch/v206/pull/10)
- [v215 #4](https://github.com/mlresearch/v215/pull/4),
  [v238 #21](https://github.com/mlresearch/v238/pull/21),
  [v247 #15](https://github.com/mlresearch/v247/pull/15),
  [v258 #8](https://github.com/mlresearch/v258/pull/8),
  [v267 #10](https://github.com/mlresearch/v267/pull/10)
- [v291 #9](https://github.com/mlresearch/v291/pull/9),
  [v300 #12](https://github.com/mlresearch/v300/pull/12),
  [v301 #7](https://github.com/mlresearch/v301/pull/7),
  [v306 #16](https://github.com/mlresearch/v306/pull/16),
  [v313 #3](https://github.com/mlresearch/v313/pull/3)
- [v315 #6](https://github.com/mlresearch/v315/pull/6),
  [v336 #7](https://github.com/mlresearch/v336/pull/7),
  [v337 #6](https://github.com/mlresearch/v337/pull/6),
  [v343 #3](https://github.com/mlresearch/v343/pull/3),
  [v362 #2](https://github.com/mlresearch/v362/pull/2)

All 38 volume pull requests are merged. GitHub Pages rebuilt each volume
from `gh-pages` without a separate trigger. The latest Pages build on every
repaired volume is `built` and matches the current `gh-pages` HEAD. The
`v306` build after hold #15 failed; the following build after unwrap #16
succeeded.

Live HTML and BibTeX no longer show the grouping braces. Named checks:

- `v80/oglic18a`: `Kreĭn`
- `v80/nickel18a`: `Poincaré-ball`
- `v80/shi18a`: `Nyström`
- `v247/qin24a`: `Poincaré`
- `v247/liu24b`: `Pólya`

A scan of all 115 repaired live abstracts found no remaining `{X}` grouping
around a decoded letter. `v139/gorbunov21a` still shows `{–}`, which is a
dash group and stays out of scope.

### Volumes without local clones (read-only, 2026-12-29)

The fleet survey covered local checkouts only. Running it on the 25
published volumes without one flagged four posts in three volumes:

- `v167/liu22a`: `H{ö}lder`
- `v222/wu24b`: `Nystr{ö}m`
- `v222/zhang24b`: `Fr{é}chet`, twice
- `v237/menart24a`: `Kurdyka-{Ł}ojasiewicz` and `Polyak-{Ł}ojasiewicz`

All four unwrap automatically. The fixes are merged
([v167 #4](https://github.com/mlresearch/v167/pull/4),
[v222 #2](https://github.com/mlresearch/v222/pull/2),
[v237 #1](https://github.com/mlresearch/v237/pull/1)) and Pages has rebuilt
each volume from the merge commit. The live HTML and BibTeX of all four posts
show the names without braces.

## References

- [v80 `40e1f0e`](https://github.com/mlresearch/v80/commit/40e1f0ee7ba77eadd08ea208078e4d881eda1e1f):
  CIP-000C dotless-i composition on `oglic18a`
- Live examples, now unwrapped: `v80/oglic18a` (`Kreĭn`),
  `v80/nickel18a` (`Poincaré-ball`), `v80/shi18a` (`Nyström`),
  `v247/qin24a` (`Poincaré`)
- [CIP-000C](cip000C.md) (dotless-i composition)
- [CIP-000E](cip000E.md) (pre-July-2018 brace restoration; leftover text-mode
  braces cleaned only on restored volumes)
- `lib/mlresearch.rb` `detex_abstract`
- `lib/restore_abstract_braces.rb` `text_markup_to_html`
- `lib/text_field_artifacts.rb` `fix_dotless_i`
