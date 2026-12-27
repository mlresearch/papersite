---
id: "2026-10-04_proper-names-editor-note"
title: "Document title proper-name bracing for editors (CIP-000B)"
status: "Completed"
priority: "Low"
created: "2026-10-04"
last_updated: "2026-11-21"
category: "documentation"
related_cips: ["000B"]
owner: "Neil Lawrence"
dependencies:
- "2026-10-04_proper-names-tests-soak"
tags:
- backlog
- documentation
- bibtex
- titles
- proper-names
---

# Task: Document title proper-name bracing (CIP-000B)

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs.

## Description

After the checker is stable, add a short editor-facing note (PMLR FAQ and/or
papersite README) on bracing proper names in titles (`{B}ayes`, `{M}arkov`)
and point at the curated dictionary. Suitable for CIP Closed → compression.

## Acceptance Criteria

- [x] FAQ or README states the bracing convention with examples
- [x] Mentions that intake lint may reject unprotected dictionary stems
- [x] Links or path to `proper_names.yml` for contributors extending the list

## Implementation Notes

Delivered early with the pmlint FAQ/SPEC install docs because intake CI already
enforces bracing on volume PRs; waiting on full soak was leaving editors without
guidance.

## Related

- CIP: 000B
- Depends on: `2026-10-04_proper-names-tests-soak`
- Companion: `2026-11-21_pmlint-faq-spec-install`

## Progress Updates

### 2026-10-04

Task created (Proposed) when CIP-000B was Accepted; implement near Closed.

### 2026-11-21

Completed: bracing examples and `proper_names.yml` link in FAQ + SPEC;
papersite README points at those pages. See
`2026-11-21_pmlint-faq-spec-install`.
