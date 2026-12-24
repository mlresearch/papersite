---
id: "2026-12-24_posts-text-artifacts-in-sectioned-volumes"
title: "19 older volumes still fail pmlint posts on PDF-extraction text artifacts"
status: "Proposed"
priority: "Low"
created: "2026-12-24"
last_updated: "2026-12-24"
category: "bugs"
related_cips: ["000C"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- bugs
- gh-pages
- pmlint
- text-artifacts
---

# Task: 19 older volumes still fail pmlint posts on PDF-extraction text artifacts

## Description

After the section fix (`2026-12-24_posts-missing-section-misgrouped`), the 45
volumes have no section errors, but 19 still fail `pmlint posts --check` on
other artifacts that predate the check: mostly PDF wrap hyphens, plus two
ligatures, one `\$`, one `\\`, and an author/`bibtex_author` mismatch in v101
and v294.

Affected volumes: v2, v10, v13, v15, v22 (14 posts), v23, v24, v29, v31, v39,
v43, v45, v49, v53, v63, v101, v189, v291, v294.

## Acceptance Criteria

- [ ] `pmlint posts --check` passes on each of the 19 volumes
- [ ] Each fix is made by a repeatable step (`pmlint posts --fix`, or a script
  committed to papersite), not a hand edit of generated text
- [ ] Wrap-hyphen fixes are reviewed by a person, since a hyphen may be genuine
- [ ] The v101 and v294 author/`bibtex_author` mismatches are resolved against
  the PDF title page

## Implementation Notes

- Work one volume per commit on `gh-pages`, using a detached worktree and
  surgical staging.
- The suspended-hyphen skip (`first- or second-order`) is already in
  `PdfWrapHyphens`, so those are not counted among the failures.
- Corrections to published text change what the site serves, so spot-check the
  live page after each Pages build.

## Related

- Task: `backlog/bugs/2026-12-24_posts-missing-section-misgrouped.md`
- Check: `lib/check_posts.rb`, `lib/pdf_wrap_hyphens.rb`

## Progress Updates

### 2026-12-24

Task created from the open items in the section task.
