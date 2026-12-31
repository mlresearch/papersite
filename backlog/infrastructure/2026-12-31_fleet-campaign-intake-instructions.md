---
id: "2026-12-31_fleet-campaign-intake-instructions"
title: "Fleet campaign: current submission instructions on unpublished volumes"
status: "In Progress"
priority: "High"
created: "2026-12-31"
last_updated: "2026-12-31"
category: "infrastructure"
related_cips: ["000A"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- infrastructure
- fleet
- documentation
---

# Task: Fleet campaign: current submission instructions on unpublished volumes

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

A volume repository gets its README and PR template from `proceedings-template`
when it is created, and does not follow later changes. Unpublished volumes
therefore lack the 20MB file size limit, and still ask for signed permission
forms in a `vXpermissions` folder.

The `intake-instructions` campaign replaces both files with the current ones.

## Acceptance Criteria

- [x] Campaign file, with a copy of the README in `templates/`
- [x] Existing files confirmed to be unedited copies of older templates
- [x] Pilot on two volumes (v338, v351)
- [x] PRs opened on v342, v345, v346, v352, v353, v354, v360, v361 and v363
- [ ] PRs merged

## Implementation Notes

- `templates/volume_readme_intake.md` has the same content as `README.md` in
  `proceedings-template`. Change both together.
- The campaign replaces whole files. Check for local edits before using it on
  any other volume.

## Progress Updates

### 2026-12-31

Task created. Campaign piloted, then applied to the other nine volumes.
