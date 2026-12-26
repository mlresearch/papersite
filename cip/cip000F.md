---
author: "Neil D. Lawrence"
created: "2026-12-26"
id: "000F"
last_updated: "2026-12-26"
status: "Proposed"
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
- [ ] Accepted - Approved, ready to start work
- [ ] In Progress - Actively being implemented
- [ ] Implemented - Work complete, awaiting verification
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
2. Protect math spans and escaped braces.
3. Remove remaining unescaped `{` and `}` outside math.
4. Restore the protected spans.

That is the same outside-math unwrap already used by
`AbstractBraceRestorer#text_markup_to_html`. This CIP does not convert
`\emph`, `{\em}` or list environments to HTML. Those current-pipeline leftovers
stay out of scope.

A blind strip of every `{x}` is unsafe. `$x^{2}$` must keep its braces, and a
decoded command can leave braces next to math. The unwrap therefore uses the
same math protection as the CIP-000E restore helper.

### Birth path and gates

`MLResearch.detex_abstract` is the write path for new volumes. After the
existing decode and `normalize_C`, it runs the unwrap above. Titles stay on
`detex`. `pmlint posts --check` and the intake text-artifact check flag an
unescaped `{` or `}` outside math in `abstract`, and an uncomposed dotless-i
accent. A published correction or a new volume then fails closed.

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

- [ ] Shared unwrap helper and unit tests
- [ ] `detex_abstract` composes dotless-i and unwraps grouping braces
- [ ] `pmlint` gates for leftover abstract braces and uncomposed dotless-i
- [ ] Read-only fleet survey
- [ ] Reviewed fleet repair, Pages rebuilds, and live checks

## References

- [v80 `40e1f0e`](https://github.com/mlresearch/v80/commit/40e1f0ee7ba77eadd08ea208078e4d881eda1e1f):
  CIP-000C dotless-i composition on `oglic18a`
- Live examples: `v80/oglic18a` (`Kre{ĭ}n`), `v80/nickel18a` (`Poincar{é}`),
  `v80/shi18a` (`Nystr{ö}m`), `v247/qin24a` (`Poincar{é}`)
- [CIP-000C](cip000C.md) (dotless-i composition)
- [CIP-000E](cip000E.md) (pre-July-2018 brace restoration; leftover text-mode
  braces cleaned only on restored volumes)
- `lib/mlresearch.rb` `detex_abstract`
- `lib/restore_abstract_braces.rb` `text_markup_to_html`
- `lib/text_field_artifacts.rb` `fix_dotless_i`
