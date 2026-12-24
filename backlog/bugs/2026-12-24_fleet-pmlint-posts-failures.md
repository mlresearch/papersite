---
id: "2026-12-24_fleet-pmlint-posts-failures"
title: "146 published volumes fail pmlint posts"
status: "In Progress"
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

- [ ] `pmlint posts --check` passes on every published volume, or the
  remaining failures are listed here with a reason
- [ ] Every fix is a repeatable step: `pmlint posts --fix`,
  `restore_name_prefixes.rb`, or an entry in `fleet/corrections/`
- [ ] Doubtful wrap-hyphen decisions and name corrections are checked against
  the PDF and approved by a person before pushing
- [ ] Mojibake is detected by `pmlint posts` and intake, and corrected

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
