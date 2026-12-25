---
id: "2026-12-25_preserve-abstract-paragraphs"
title: "Preserve paragraph breaks in BibTeX abstracts and restore across published volumes"
status: "In Progress"
priority: "Medium"
created: "2026-12-25"
last_updated: "2026-12-25"
category: "features"
related_cips: ["000D"]
owner: "Neil Lawrence"
dependencies:
- "2026-12-25_citeproc-yaml-unquoted-names"
tags:
- backlog
- abstracts
- bibtex
- jekyll-theme
- retrospective
- data-integrity
---

# Task: Preserve paragraph breaks in BibTeX abstracts and restore across published volumes

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

`bibtex-ruby`'s default `strip: true` option runs `gsub!(/\n\s*/, ' ')` on
every BibTeX string literal, collapsing blank lines (`\n\n`) in submitted
`.bib` abstracts to a single space during volume creation. Of 30,299 local
published posts, only two have paragraph breaks (both added later by hand on
`gh-pages`), whereas 15 abstracts across just four `.bib` files currently on
`main` (`v167`, `v189`, `v284`, `v305`) contain genuine multi-paragraph
abstracts.

[CIP-000D](../../cip/cip000D.md) specifies the full design across intake,
`jekyll-theme` rendering/exports, and zero-clobber retrospective restoration
from the submitted `.bib` files preserved in each volume repository's Git
history. Implementation waits on review and acceptance of CIP-000D.

## Acceptance Criteria

- [x] CIP-000D reviewed and accepted.
- [x] `papersite` intake preserves paragraph breaks (`\n\n` and `\par`) as
      `"\n\n"` in `abstract` and `note`, folds single line wraps to spaces,
      and normalizes CRLF inputs, with unit tests (`test/test_abstract_paragraphs.rb`).
- [x] `mlresearch/jekyll-theme` renders multi-paragraph abstracts as `<p>`
      elements in `_includes/paper_abstract.html` without mangling MathJax
      underscores, while keeping RIS, EndNote, and Open Graph metadata
      single-line (`tests/python/test_citeproc_template.py`).
- [x] Read-only retrospective survey completed across published volume
      repositories (`ruby lib/restore_abstract_paragraphs.rb --fleet-survey ~/mlresearch`):
      334 volumes scanned, 47 volumes with 413 multi-paragraph `.bib`
      abstracts — 7 already formatted (`<br><br>`/`<ul>`/`\n\n`), 371 exact
      unedited restores (Case A), 29 post-edited boundary splices (Case C),
      and only 6 manual-review cases (Case D: 3 in `v65`, 2 in `v76`, 1 in
      `v247`).
- [ ] Approved retrospective pass applied across affected `gh-pages`
      volumes (coordinated with
      [2026-12-25_carriage-returns-in-abstracts](../bugs/2026-12-25_carriage-returns-in-abstracts.md))
      and verified with `pmlint posts --check --changed`.

## Implementation Notes

- Do not use `markdownify` in `paper_abstract.html`: kramdown interprets
  `_` inside `$x_1 + x_2$` as `<em>`, breaking MathJax. Split on `"\n\n"`
  into `<p>…</p>` blocks instead.
- Never overwrite a `gh-pages` post wholesale from its intake `.bib`: compare
  against the legacy flattened output first so post-publication edits are
  never clobbered (see CIP-000D §3).

## Related

- CIP: `000D`
- Bugs: `2026-12-25_citeproc-yaml-unquoted-names`,
  `2026-12-25_carriage-returns-in-abstracts`

## Progress Updates

### 2026-12-25

Task created with Proposed status alongside CIP-000D after tracing why only
two of 30,299 published posts contained paragraph breaks.
