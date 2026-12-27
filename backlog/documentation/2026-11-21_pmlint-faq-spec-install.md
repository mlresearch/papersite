---
id: "2026-11-21_pmlint-faq-spec-install"
title: "Document pmlint local install in FAQ and SPEC"
status: "Completed"
priority: "High"
created: "2026-11-21"
last_updated: "2026-11-21"
category: "documentation"
related_cips: ["0008", "000B"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- documentation
- pmlint
- faq
- spec
---

# Task: Document pmlint local install (FAQ + SPEC)

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs.

## Description

Intake PR templates tell volume editors to run `pmlint --check` locally, but
the public FAQ and SPEC did not explain how to install it. Add editor-facing
install/run guidance and point papersite README / intake PR template at that
FAQ entry. Include title bracing notes already required by CIP-000B intake lint.

## Acceptance Criteria

- [x] FAQ explains install (curl one-liner), Ruby requirement, `--fix` / `--check`
- [x] FAQ notes title bracing vs auto-fix scope; links `proper_names.yml`
- [x] SPEC mentions `pmlint` CI and links the FAQ; bracing convention under titles
- [x] papersite README documents curl install and links FAQ/SPEC
- [x] Intake PR template links the FAQ install section

## Implementation Notes

- FAQ/SPEC source: `mlresearch.github.io` (`faq.html`, `spec.html`)
- Installer already supports curl|bash (`bin/install-pmlint` clones papersite)

## Related

- CIP: 0008, 000B
- FAQ: https://proceedings.mlr.press/faq.html
- SPEC: https://proceedings.mlr.press/spec.html
- Related: `2026-10-04_proper-names-editor-note`

## Progress Updates

### 2026-11-21

Task created and completed: FAQ section, SPEC 1.4, papersite README + intake
PR template updates; proper-names editor note closed in the same pass.
