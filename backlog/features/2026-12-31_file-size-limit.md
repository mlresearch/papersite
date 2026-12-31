---
id: "2026-12-31_file-size-limit"
title: "Set a 20MB limit on paper and supplementary files"
status: "Completed"
priority: "Medium"
created: "2026-12-31"
last_updated: "2026-12-31"
category: "features"
related_cips: []
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- features
- pmlint
- documentation
---

# Task: Set a 20MB limit on paper and supplementary files

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

The specification, the proceedings template and `pmlint` say nothing about file
size, and volumes are getting much larger. For CoRL, the paper PDFs total:

| Volume | Year | Papers | Total | Over 20MB |
|---|---|---|---|---|
| v205 | 2022 | 197 | 1.20GB | 10 |
| v229 | 2023 | 199 | 2.18GB | 31 |
| v270 | 2024 | 264 | 3.60GB | 51 |
| v305 | 2025 | 263 | 3.88GB | 76 |
| v324 | 2026 | 687 | 8.76GB | 141 |

(Sizes in this table are decimal: 1MB = 1,000,000 bytes.)

A file stays in the git history once merged, so replacing it later makes the
repository larger. The limit has to be known before submission.

## Acceptance Criteria

- [x] `pmlint --check` lists paper and supplementary files over 20MB
- [x] Regression tests cover the check
- [x] The limit is in `spec.html` (`mlresearch.github.io`)
- [x] The limit is in the README and PR template of `proceedings-template`
- [x] Merged to `main`
- [x] An error for volumes published on or after 2027-01-01, a warning before

## Implementation Notes

- Volumes published on or before 2026-12-31 get a warning, because their
  editors were not told about the limit. If `published` is not set, `pmlint`
  goes by today's date.
- 20MB is taken as 20 x 1024 x 1024 bytes, the more generous reading.
- The limit is per file. It does not cap the size of a volume: most of the growth
  in v324 comes from the number of papers.
- Volumes already submitted are not changed.

## Related

- Tests: `tests/test_check_volume.sh`

## Progress Updates

### 2026-12-31

Task created. Check, tests and documentation drafted.

Merged in PR #41, with matching changes to the specification and
`proceedings-template`. Status → Completed.
