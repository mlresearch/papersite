---
id: "2026-12-25_restore-braces-fleet-apply"
title: "Apply reviewed brace restoration across eligible volumes"
status: "Ready"
priority: "Medium"
created: "2026-12-25"
last_updated: "2026-12-25"
category: "features"
related_cips: ["000E"]
owner: "Neil Lawrence"
dependencies: ["2026-12-25_restore-braces-fleet-survey"]
tags:
- backlog
- abstracts
- retrospective
- fleet
---

# Task: Apply reviewed brace restoration across eligible volumes

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

Using the survey, decide which volumes proceed, review the divergent posts (defaulting to the `.bib` text after review, as learned on `v65`), then restore volume by volume.

## Acceptance Criteria

- [ ] Neil approves the list of volumes to proceed
- [ ] Divergent posts are reviewed and each is restored or deliberately left, with the decision recorded
- [ ] Each volume is one commit on `gh-pages`, naming the `.bib` and counts per class
- [ ] `pmlint posts --check` passes on every changed post
- [ ] After each Pages rebuild, spot-checked pages show no LaTeX commands outside maths
- [ ] `v247` `cohen24b` and `esposito24a` list environments handled (tracked in the `v65` bug task)

## Implementation Notes

Do not run until the survey has been reviewed. Apply in small batches and check rendered pages after each. Do not stage unrelated files.

## Related

- CIP: 000E
- Bug: `2026-12-25_v65-abstract-brace-stripping` (pilot and findings)

## Progress Updates

### 2026-12-25

Task created with Ready status when CIP-000E was accepted.
