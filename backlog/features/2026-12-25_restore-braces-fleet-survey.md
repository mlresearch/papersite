---
id: "2026-12-25_restore-braces-fleet-survey"
title: "Survey the 98 candidate volumes for brace-stripped abstracts"
status: "Ready"
priority: "High"
created: "2026-12-25"
last_updated: "2026-12-25"
category: "features"
related_cips: ["000E"]
owner: "Neil Lawrence"
dependencies: ["2026-12-25_restore-braces-tool"]
tags:
- backlog
- abstracts
- retrospective
- survey
---

# Task: Survey the 98 candidate volumes for brace-stripped abstracts

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

Run the tool read-only across the volumes built before July 2018 and record, per volume, whether an intake `.bib` exists, whether it passes the model validation gate, and the count of posts per class.

## Acceptance Criteria

- [ ] Survey report (per volume: `.bib` found, gate pass or fail, counts per class) is saved in the repository or linked from the CIP
- [ ] Volumes that fail the gate are listed with the reason and left alone
- [ ] No volume is modified
- [ ] CIP-000E Implementation Status updated with the totals

## Implementation Notes

Read-only; no `--fix`. Early volumes (`v1` to `v50`, `r*`) were largely imported from the JMLR W&CP site and may have no intake `.bib`, so expect many to be reported as ineligible rather than restored.

## Related

- CIP: 000E
- Bug: `2026-12-25_v65-abstract-brace-stripping` (pilot and findings)

## Progress Updates

### 2026-12-25

Task created with Ready status when CIP-000E was accepted.
