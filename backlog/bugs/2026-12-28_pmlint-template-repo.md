---
id: "2026-12-28_pmlint-template-repo"
title: "pmlint fails on proceedings-template, which has no volume number"
status: "Completed"
priority: "Low"
created: "2026-12-28"
last_updated: "2026-12-28"
category: "bugs"
related_cips: ["0008"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- pmlint
- ci
---

# Task: pmlint fails on proceedings-template, which has no volume number

## Description

The `pmlint` workflow also runs on `mlresearch/proceedings-template`. `pmlint`
could not infer a `vNNN`/`rNNN` id there and exited 1 with its usage message, so
every pull request to the template failed the check.

## Acceptance Criteria

- [x] `pmlint --check` recognises the template by directory, git remote or `GITHUB_REPOSITORY`, and skips with exit 0
- [x] It fails with a clear message if `.bib` or PDF files are added to the template
- [x] Other directories without a volume id still fail
- [x] Covered in `tests/test_pmlint.sh`

## Progress Updates

### 2026-12-28

Fixed in `bin/pmlint`. The template's workflow uses the latest papersite, so it
needs no change.
