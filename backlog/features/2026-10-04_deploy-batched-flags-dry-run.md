---
id: "2026-10-04_deploy-batched-flags-dry-run"
title: "Add deploy_volume.sh batched flags and dry-run letter counts"
status: "Completed"
priority: "High"
created: "2026-10-04"
last_updated: "2026-12-27"
category: "features"
related_cips: ["0007"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- deploy
- batched
- dry-run
---

# Task: Batched deploy flags and dry-run (CIP-0007)

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs.

## Description

Extend `bin/deploy_volume.sh` with flag parsing and a non-mutating plan:

- `--batched` — force letter-batched mode
- `--batch-threshold N` — auto-batch when `max(assets, posts) > N` (default 500)
- `--dry-run` — print letter → asset/post counts, chosen mode, and planned steps; no git writes/pushes
- `--from-letter X` — parse and report resume start (full resume behaviour in path task)
- Keep existing `SKIP_CONFIRM=1`

Refactor enough helpers (`count_by_letter`, mode selection) that the batched path task can call them.

## Acceptance Criteria

- [x] New flags parse without breaking the legacy no-flag invocation
- [x] `--dry-run` exits 0 with per-letter counts and mode; no commits/pushes
- [x] Threshold and `--batched` select mode as specified in CIP-0007
- [x] `--from-letter` is accepted (resume execution may land in path task)

## Implementation Notes

Letter key = first character of paper filestub / PDF stem, lowercase `a`–`z`.
Document non-`a–z` stems if encountered (skip or bucket — decide in path task).

## Related

- CIP: 0007
- Next: `2026-10-04_deploy-batched-path`

## Progress Updates

### 2026-10-04

Task created as Ready when CIP-0007 was Accepted.

### 2026-12-27

Flags, mode selection and `--dry-run` added, with tests in
`tests/test_deploy_volume.sh`. Decisions for the path task:

- `--from-letter` implies `--batched`, since there is nothing to resume otherwise.
- Until the batched path exists, `--batched` without `--dry-run` stops with an
  error. A volume over the threshold still deploys as single commits, as
  before, but with a warning.
- Ids that do not start with a to z are counted under `other`. The path task
  must push them too.
- Both branches need `strip_permission_forms` in the batched path as well.

To be marked Completed when merged.

### 2026-12-27

Merged in PR #29. Status → Completed.
