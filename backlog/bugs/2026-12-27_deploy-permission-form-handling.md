---
id: "2026-12-27_deploy-permission-form-handling"
title: "deploy_volume.sh does not remove permission forms as the README says"
status: "Completed"
priority: "High"
created: "2026-12-27"
last_updated: "2026-12-27"
category: "bugs"
related_cips: []
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- bugs
- deployment
- pmlint
- permission-forms
---

# Task: deploy_volume.sh does not remove permission forms as the README says

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

The README says permission form folders are removed during deployment, but
`deploy_volume.sh` has no step that does this. It relies on the forms having
been removed, and the removal committed, before the script is run. `pmlint`
skips these folders without saying so.

The script should do what the README describes, and `pmlint` should tell
volume editors when a submission contains signed forms.

## Acceptance Criteria

- [x] `deploy_volume.sh` removes permission forms from `main` before `gh-pages` is created, and from an existing `gh-pages`
- [x] Forms on disk are moved outside the repository, not deleted
- [x] Deployment stops if another tracked file looks like a form
- [x] `pmlint` warns when a volume directory contains forms
- [x] README describes the actual behaviour
- [x] Regression tests cover the script and run in CI
- [x] Merged to `main`

## Implementation Notes

- `pmlint` gives a warning, not an error, because the submission instructions
  are not yet consistent about how forms should be sent.
- The path patterns are in both `bin/deploy_volume.sh` and
  `lib/check_volume.rb`, and need to be kept in step.
- No CIP: this makes the script match its documented behaviour.

## Related

- Tests: `tests/test_deploy_volume.sh`, `tests/test_check_volume.sh`

## Progress Updates

### 2026-12-27

Task created. Script, `pmlint` warning, README and tests written.

Merged in PR #27. Status → Completed.
