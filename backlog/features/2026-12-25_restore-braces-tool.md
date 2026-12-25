---
id: "2026-12-25_restore-braces-tool"
title: "Build lib/restore_abstract_braces.rb for CIP-000E"
status: "Ready"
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

- [ ] `lib/restore_abstract_braces.rb` has a read-only `--fleet-survey ROOT` mode and a per-volume `-d VOL_DIR [--fix]` mode
- [ ] Locates the intake `.bib` in Git history and matches posts by first page
- [ ] Model validation gate: a volume is eligible only if the 2017 model reproduces every first-published abstract (whitespace-normalized)
- [ ] Classifies posts as unaffected, unedited damage, edits on the path, or divergent, and reports the divergent ones
- [ ] Converts text-mode markup to HTML with maths protected, and skips and reports any post with a LaTeX command left outside maths
- [ ] Writes through `AbstractParagraphRestorer.rewrite_post_abstract` so only `abstract` changes
- [ ] Unit tests cover the legacy model, the path test, and the HTML conversion, and pass
- [ ] Re-running on `v65` reproduces the pilot classification (44 restored, 32 unaffected)

## Implementation Notes

The pilot scripts are in `/tmp/v65audit/` (`audit.rb`, `between.py`, `scan_text_mode.py`, `apply.rb`) and may be gone; the methods are recorded in CIP-000E. Share helpers with `lib/restore_abstract_paragraphs.rb` (CIP-000D). Support a per-post author-macro map (for example `\x` to `x`, `\R` to `\mathbb{R}`) as in the pilot. Verify the tool against `v65` before running it on anything else.

## Related

- CIP: 000E
- Bug: `2026-12-25_v65-abstract-brace-stripping` (pilot and findings)

## Progress Updates

### 2026-12-25

Task created with Ready status when CIP-000E was accepted.
