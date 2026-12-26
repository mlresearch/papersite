---
id: "2026-12-25_og-description-strip-html"
title: "Strip HTML from Open Graph description in jekyll-theme"
status: "Completed"
priority: "Low"
created: "2026-12-25"
last_updated: "2026-12-26"
category: "features"
related_cips: ["000E"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- theme
- abstracts
---

# Task: Strip HTML from Open Graph description in jekyll-theme

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

`_includes/paper_open_graph_meta.html` emits `page.abstract` without `strip_html`, so restored abstracts containing HTML markup would show literal tags in link previews. Add `strip_html` before `normalize_whitespace`, as `paper_twitter_meta.html` does.

## Acceptance Criteria

- [x] `paper_open_graph_meta.html` strips HTML from the description
- [x] A page whose abstract contains `<em>` or `<ul>` shows plain text in `og:description` after the theme change
- [x] Change merged in `mlresearch/jekyll-theme`

## Implementation Notes

The theme change is in a different repository (`mlresearch/jekyll-theme`), so this task needs a PR there. Check the rendered `og:description` on a volume that already has HTML in abstracts.

## Related

- CIP: 000E
- Bug: `2026-12-25_v65-abstract-brace-stripping` (pilot and findings)

## Progress Updates

### 2026-12-25

Task created with Ready status when CIP-000E was accepted.

### 2026-12-26

Theme change merged after the fleet restorations, in
[jekyll-theme #2](https://github.com/mlresearch/jekyll-theme/pull/2)
(`3891bd5`). The include now uses
`strip_html | normalize_whitespace | truncate: 200`. After Pages rebuilds,
live `og:description` on `v65/blum17a`, `v65/locatelli17a` and
`v65/chen17a` is plain text. After the fleet Pages rebuild that picked up
jekyll-theme `#3`, live `og:description` on scanned restored volumes,
`v80`, `v202`, `v247` and `v349` remains plain text. `v1` is still on
the previous theme build.
