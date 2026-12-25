---
id: "2026-12-25_restore-braces-tool"
title: "Build lib/restore_abstract_braces.rb for CIP-000E"
status: "Completed"
priority: "High"
created: "2026-12-25"
last_updated: "2026-12-25"
category: "features"
related_cips: ["000E"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- abstracts
- latex
- retrospective
- tooling
---

# Task: Build lib/restore_abstract_braces.rb for CIP-000E

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

Turn the `v65` pilot scripts (the legacy 2017 model, the classification, the LCS path test and the text-mode-to-HTML conversion) into a tested tool, following CIP-000E sections 1 to 4. Safe by default: read-only unless `--fix` is given.

## Acceptance Criteria

- [x] `lib/restore_abstract_braces.rb` has a read-only `--fleet-survey ROOT` mode and a per-volume `-d VOL_DIR [--fix]` mode
- [x] Locates the intake `.bib` in Git history and matches posts by first page
- [x] Model validation gate: a volume is eligible only if the 2017 model reproduces every first-published abstract (whitespace-normalized)
- [x] Classifies posts as unaffected, unedited damage, edits on the path, or divergent, and reports the divergent ones
- [x] Converts text-mode markup to HTML with maths protected, and skips and reports any post with a LaTeX command left outside maths
- [x] Writes through `AbstractParagraphRestorer.rewrite_post_abstract` so only `abstract` changes
- [x] Unit tests cover the legacy model, the path test, and the HTML conversion, and pass
- [x] Re-running on `v65` reproduces the pilot classification (44 restored, 32 unaffected)
- [x] Fleet survey mode runs read-only across all volumes

## Implementation Notes

The pilot scripts are in `/tmp/v65audit/` (`audit.rb`, `between.py`, `scan_text_mode.py`, `apply.rb`) and may be gone; the methods are recorded in CIP-000E. Share helpers with `lib/restore_abstract_paragraphs.rb` (CIP-000D). Support a per-post author-macro map (for example `\x` to `x`, `\R` to `\mathbb{R}`) as in the pilot. Verify the tool against `v65` before running it on anything else.

## Related

- CIP: 000E
- Bug: `2026-12-25_v65-abstract-brace-stripping` (pilot and findings)

## Progress Updates

### 2026-12-25

Task created with Ready status when CIP-000E was accepted.

Built `lib/restore_abstract_braces.rb` and `test/test_restore_abstract_braces.rb`
(20 tests, added to `test/run_tests.rb`). On `v65` as it stood before the
pilot (parent of `4f27da7`) the tool reproduces the pilot classification
exactly, and with the reviewed divergent posts accepted and the pilot's macro
map its output matches the live pilot result for 73 of 76 posts. The other
three (`andoni17a`, `chen17b`, `gamarnik17a`) exposed literal text-mode braces
the pilot left on live pages; the tool now removes unescaped braces outside
math, adds a `markup` class for posts that only need that conversion, and
fixed the three in `v65` `3731b56`.

Found while testing: `facets/symbol/call` (loaded by `lib/mlresearch.rb`)
defines `Symbol#call`, which makes test-unit treat assertion failures as
handled, so failing tests report "0 failures" and only the pass percentage
drops. The new test file removes `Symbol#call`; rerunning the other suites
with the same fix found no hidden failures.
