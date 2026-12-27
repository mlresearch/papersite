---
id: "2026-10-04_deploy-batched-path"
title: "Implement letter-batched deploy path in deploy_volume.sh"
status: "Completed"
priority: "High"
created: "2026-10-04"
last_updated: "2026-12-27"
category: "features"
related_cips: ["0007"]
owner: "Neil Lawrence"
dependencies:
- "2026-10-04_deploy-batched-flags-dry-run"
tags:
- backlog
- deploy
- batched
- gh-pages
---

# Task: Letter-batched deploy path (CIP-0007)

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs.

## Description

Implement the batched publish path in `bin/deploy_volume.sh`:

1. Assets → `main` only, letter by letter (+ push); honour `--from-letter`
2. Create/update `gh-pages` without leaving assets on that branch
3. Scaffolding commit once on `gh-pages` (Gemfile, `_config.yml`, `index.html`,
   volume README, PR template via `/bin/cp -f`)
4. Posts → `gh-pages` only, letter by letter (never commit posts to `main`)
5. Remove `.bib` from `gh-pages`; ensure `main` has volume README and no Jekyll/posts

Retain the legacy single-commit path when under threshold and not `--batched`.

## Acceptance Criteria

- [x] Batched mode never commits `_posts/` to `main`
- [x] After success, branch invariants from CIP-0007 hold
- [x] `--from-letter` resumes without redoing earlier letters
- [x] Progress lines per letter (`=== letter: N files ===` / `OK letter`)
- [x] Legacy path still works for small volumes under threshold
- [x] Volume README (not template) present on `main` after cleanup

## Implementation Notes

Encode v306 lessons from CIP-0007 Detailed Description. Serial letter pushes
only (no parallel). Do not implement fleet PR install (CIP-000A).

## Related

- CIP: 0007
- Depends on: `2026-10-04_deploy-batched-flags-dry-run`
- Next: `2026-10-04_deploy-batched-docs-tests`
- Prior completed deploy script task: `2025-10-07_new-deploy-script`

## Progress Updates

### 2026-10-04

Task created as Ready when CIP-0007 was Accepted.

### 2026-12-27

Implemented, with these design decisions:

- `gh-pages` is built in a temporary git worktree, so the generated posts stay
  in the volume directory until everything has been pushed.
- `--from-letter` applies to assets only. Posts are pushed after all the assets,
  so skipping their earlier letters could leave them unpublished. Every step
  skips what is already done, so a stopped deployment can simply be run again.
- The script checks that all assets are committed before it starts `gh-pages`.
- It stops rather than replace a post or site file on `gh-pages` that differs
  from the generated one, as it may have been corrected.
- `.bib` files are committed on `main` and removed at the end, so they stay in
  its history. They never go on `gh-pages`.
- Ids that do not start with a to z are pushed last, as `other`.
- The intake `pmlint.yml` workflow is not copied to `gh-pages`. The
  single-commit path leaves it there, where it only skips.

Tests compare both paths' final branches, and make pushes fail in each phase
before resuming. A run with the v306 paper ids and small dummy files, to a local
origin, pushed all 6,552 assets and posts. Not yet used on a real volume.
