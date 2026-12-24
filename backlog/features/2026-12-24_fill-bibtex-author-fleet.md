---
id: "2026-12-24_fill-bibtex-author-fleet"
title: "Add bibtex_author to the remaining published volumes"
status: "Proposed"
priority: "Low"
created: "2026-12-24"
last_updated: "2026-12-24"
category: "features"
related_cips: ["000C"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- gh-pages
- bibtex
- posts
---

# Task: Add bibtex_author to the remaining published volumes

## Description

`bibtex_author` snapshots the BibTeX author string in each post. It lets
`pmlint posts` check names against the BibTeX and keeps unbraced TeX name
commands out of the published citation. v40, v78 and v69 were filled with
`lib/fill_bibtex_author.rb`; 73 more published volumes still lack the field.

## Acceptance Criteria

- [ ] Fleet scan lists every volume whose posts lack `bibtex_author`
- [ ] `fill_bibtex_author.rb --fix` is run per volume; names that cannot be
  encoded (exit code 2) are resolved by hand and recorded
- [ ] `pmlint posts --check` consistency passes after each fill
- [ ] Live BibTeX is spot-checked for each volume

## Implementation Notes

- The script is check-only by default, and `--fix` inserts one line before
  `author:`; nothing else in the post changes.
- Volumes that fail on other artifacts will still fail overall; the fill does
  not depend on those fixes. See
  `2026-12-24_posts-text-artifacts-in-sectioned-volumes`.
- Fleet runs mass-push to `gh-pages`, so batch deliberately and keep one commit
  per volume.

## Related

- Task: `backlog/bugs/2026-12-24_unbraced-name-commands-published.md`
- Script: `lib/fill_bibtex_author.rb`

## Progress Updates

### 2026-12-24

Task created. v40, v78 and v69 done; 73 volumes remain.
