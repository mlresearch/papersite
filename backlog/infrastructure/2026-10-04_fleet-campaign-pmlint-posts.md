---
id: "2026-10-04_fleet-campaign-pmlint-posts"
title: "Fleet campaign pmlint-posts-ci: config, pilot, bulk PRs"
status: "Completed"
priority: "High"
created: "2026-10-04"
last_updated: "2026-12-30"
category: "infrastructure"
related_cips: ["000A", "0009"]
owner: "Neil Lawrence"
dependencies:
- "2026-10-04_pmfleet-apply-status"
- "2026-10-04_fleet-campaign-schema-docs"
# both dependencies Completed
tags:
- backlog
- fleet
- pmlint
- posts
- campaign
---

# Task: Campaign pmlint-posts-ci (CIP-000A / CIP-0009)

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs.

## Description

Roll out the posts lint workflow to published volumes:

1. Add `fleet/campaigns/pmlint-posts-ci.yml` (source =
   papersite posts workflow example → volume `.github/workflows/…`)
2. Target branch policy: `gh-pages-if-posts` (or documented equivalent)
3. Pilot on a small published cohort; fix classifiers / branch detection
4. Bulk `apply --open-prs`; track `status` until `missing` is empty or
   accounted as skip/custom

Finishes the fleet half of REQ-0005 / CIP-0009 soak follow-on.

## Acceptance Criteria

- [x] Campaign YAML committed and loadable by `pmfleet`
- [x] Pilot PRs opened and validated (workflow runs on `_posts` changes)
- [x] Bulk apply completed or remaining gaps explicitly skip/custom
- [x] No force-push; custom repos left alone unless strategy documented

## Implementation Notes

Status Proposed until apply tool exists. Coordinate with any still-open
`fix/posts-yaml-lint` volume data PRs — CI install is separate from data
fixes.

## Related

- CIP: 000A, 0009
- REQ: 0005
- Depends on: apply tool + schema docs
- Sibling: `2026-10-04_fleet-campaign-pmlint-intake`

## Progress Updates

### 2026-10-04

Task created as Proposed when CIP-000A was Accepted (blocked on pmfleet apply).

### 2026-10-04

Campaign YAML landed with inventory/plan work
(`fleet/campaigns/pmlint-posts-ci.yml`). Pilot/bulk still blocked on apply.

### 2026-10-04

Unblocked: `pmfleet apply`/`status` Complete. Status → Ready for pilot.

### 2026-10-04

Pilot `--limit 5` opened PRs on clean volumes (v139/v141/v142/v145/v146),
then **closed and branches deleted** — prefer proving CI on a volume that
already has a `fix/posts-yaml-lint` data PR before fleet rollout.

Proved on v18 (`mlresearch/v18#1`, Actions green), then opened the same
combined data-fix + workflow PRs for the other 16 soak volumes (see
progress / GH). Remaining fleet work: volumes that need workflow-only
install (no data fix).

### 2026-12-29

Every published volume with a local clone has the workflow. 25 published
volumes with no local clone do not, because `pmfleet --clones-dir` only sees
clones: `v167`, `v195`, `v202`, `v205`, `v210`, `v219`, `v222`, `v225`,
`v227`, `v231`, `v233`, `v234`, `v236`, `v237`, `v240`, `v251`, `v254`,
`v262`, `v264`, `v265`, `v270`, `v272`, `v274`, `v275` and `v280`.

`pmlint posts --check` passes on nine of them (`v219`, `v225`, `v234`,
`v240`, `v251`, `v262`, `v264`, `v265`, `v280`) and fails on the other 16,
which need data fixes too.

`pmfleet` classifies the checked-out branch, so it reports published
volumes whose clone is on `main` as `missing`. Check `origin/gh-pages`
before opening PRs from its list. `v306` has a working but older copy of
the workflow.

### 2026-12-30

The 25 volumes without local clones are done, one merged PR each. Fifteen
also needed corrections, to 56 posts in total. `pmlint posts --check` passes
on all 25, and the corrected text is on the live pages.

Checked on GitHub rather than from local clones: all 357 volumes with
`_posts` on `gh-pages` have the workflow. The other 13 volume repos have no
published posts yet, and `deploy_volume.sh` installs it when they do.

331 volumes have one of two older copies of the workflow, without the
read-only `permissions` block added in #25. The check itself is the same.
