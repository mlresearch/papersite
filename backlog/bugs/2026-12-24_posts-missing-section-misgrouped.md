---
id: "2026-12-24_posts-missing-section-misgrouped"
title: "Posts without a section are listed under the last section heading"
status: "Completed"
priority: "High"
created: "2026-12-24"
last_updated: "2026-12-24"
category: "bugs"
related_cips: []
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- bugs
- gh-pages
- sections
---

# Task: Posts without a section are listed under the last section heading

## Description

`jekyll-theme/_includes/pmlr/home.html` lists each declared section's posts
under its heading, then appends every post with no `section` after the
last heading. In volumes that declare sections, an unsectioned post therefore
appears to belong to whichever section is last. On v40 the "Regular Papers"
heading was empty and its 70 papers were listed under "Open Problems".

`pmlint posts` already reported this ("missing section"); a fleet scan of 327
published volumes found 45 affected, almost all from before sections were
set by `create_volume`.

## Acceptance Criteria

- [x] Every post in a volume that declares sections has a `section` that
  matches one of them
- [x] No declared section heading is empty on the live page (v189 aside, below)
- [x] Live paper count per volume equals its post count
- [x] `pmlint posts --check` reports no section errors on the 45 volumes

## Implementation Notes

Classification from each `_config.yml`:

- 39 volumes declare `default`, and it was the only empty section: the
  unsectioned posts are its papers.
- v8, v9 had every post unsectioned; the preface post was identified by
  title and roman/early page numbers.
- v101, v189 declare no `default`; the unsectioned posts all belong to the
  one empty non-preface section.
- v291, v294 had a single unsectioned post each, placed by title or page range.

The line `section: NAME` was inserted before `layout:` in each post's
frontmatter (insertion only; no other line changed). 1583 posts in all:

| Volume | Posts | Section | Commit |
|---|---|---|---|
| v2 | 85 | → `default` | `ff83ef5` |
| v4 | 12 | → `default` | `6a60863` |
| v7 | 9 | → `default` | `a3a0b59` |
| v8 | 12 | `dzeroski10a` → `preface`; rest → `default` | `0540f51` |
| v9 | 126 | `teh10a` → `preface`; rest → `default` | `6dba0b2` |
| v10 | 10 | → `default` | `cd747b4` |
| v11 | 21 | → `default` | `f3f3095` |
| v13 | 22 | → `default` | `56b2d5f` |
| v14 | 5 | → `default` | `c58c623` |
| v15 | 92 | → `default` | `e9ccaff` |
| v16 | 8 | → `default` | `c85f371` |
| v17 | 9 | → `default` | `699d9c5` |
| v18 | 9 | → `default` | `b40b62d` |
| v19 | 42 | → `default` | `6791983` |
| v20 | 23 | → `default` | `759413c` |
| v21 | 28 | → `default` | `add48b5` |
| v22 | 157 | → `default` | `136eae7` |
| v23 | 46 | → `default` | `b8aa178` |
| v24 | 12 | → `default` | `a5860a3` |
| v25 | 36 | → `default` | `34f0d38` |
| v26 | 6 | → `default` | `b159916` |
| v27 | 9 | → `default` | `ad1e1ba` |
| v29 | 32 | → `default` | `be5d3eb` |
| v30 | 47 | → `default` | `d8d8851` |
| v31 | 65 | → `default` | `7c4ae42` |
| v33 | 118 | → `default` | `56c0865` |
| v34 | 13 | → `default` | `6124ce8` |
| v35 | 52 | → `default` | `d1c350a` |
| v36 | 15 | → `default` | `cb26232` |
| v39 | 25 | → `default` | `1a5ab7a` |
| v40 | 70 | → `default` | `90389c1` |
| v41 | 6 | → `default` | `c888392` |
| v42 | 8 | → `default` | `8c4e807` |
| v43 | 9 | → `default` | `f6de6dd` |
| v45 | 28 | → `default` | `e5015da` |
| v47 | 4 | → `default` | `255872d` |
| v49 | 63 | → `default` | `163f50b` |
| v50 | 4 | → `default` | `595ff8d` |
| v52 | 46 | → `default` | `f58e1a3` |
| v53 | 7 | → `default` | `d06aad9` |
| v63 | 29 | → `default` | `de52977` |
| v101 | 78 | → `Accepted Papers` (no `default` declared) | `db94db6` |
| v189 | 83 | → `Contributed Papers`; `Preface` heading still empty (no preface post) | `d5ada57` |
| v291 | 1 | `genalti25a` → `Open Problems` (title "Open Problem: …") | `0899a8b` |
| v294 | 1 | `mirsch25a` → `Extended Abstracts` (pages 403–409, inside that range) | `8b56d7d` |

Verified on the live site after each Pages build: every heading has papers
(except v189 `Preface`) and the totals match.

Open, for the volume editors or a separate change:

- v189 declares `Preface` but has no preface post, so the heading is empty.
  Either add the preface or drop the section from `_config.yml`.
- v291 `genalti25a` (Open Problems) has `firstpage: 1`, `lastpage: 5`,
  while the other open problems run 6210–6234 with a gap at 6215–6219,
  which is probably where it belongs. Not changed: pages affect citations.
- 19 of the 45 volumes still fail `pmlint posts` on unrelated, pre-existing
  text artifacts (mostly PDF wrap hyphens; also two ligatures, one `\$`, one
  `\\`, and an author/`bibtex_author` mismatch in v101 and v294): v10,
  v13, v15, v22 (14), v23, v24, v29, v31, v39, v43, v49, v53, v63, v189,
  v291, v2, v45, v101, v294.

## Related

- Theme: `mlresearch/jekyll-theme` `_includes/pmlr/home.html`
- Check: `lib/check_posts.rb` `check_section_field` / `check_section_coverage`

## Progress Updates

### 2026-12-24

Found while investigating the v40 `Goix15` lint failure left over from
CIP-000C. Fleet scan, classification, fixes and live verification completed
the same day.
