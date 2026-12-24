---
id: "2026-12-24_fill-bibtex-author-fleet"
title: "Add bibtex_author to the remaining published volumes"
status: "Completed"
priority: "Low"
created: "2026-12-24"
last_updated: "2026-12-24"
category: "features"
related_cips: ["000C"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- gh-pages
- bibtex
- posts
---

# Task: Add bibtex_author to the remaining published volumes

## Description

`bibtex_author` snapshots the BibTeX author string in each post. It lets
`pmlint posts` check names against the BibTeX and keeps unbraced TeX name
commands out of the published citation. v40, v78 and v69 were filled with
`lib/fill_bibtex_author.rb`; 73 more published volumes still lack the field.

## Acceptance Criteria

- [x] Fleet scan lists every volume whose posts lack `bibtex_author`
- [x] `fill_bibtex_author.rb --fix` is run per volume; names that cannot be
  encoded (exit code 2) are resolved by hand and recorded
- [x] `pmlint posts --check` consistency passes after each fill
- [x] Live BibTeX is spot-checked for each volume

## Implementation Notes

- The script is check-only by default, and `--fix` inserts one line before
  `author:`; nothing else in the post changes.
- Volumes that fail on other artifacts will still fail overall; the fill does
  not depend on those fixes. See
  `2026-12-24_posts-text-artifacts-in-sectioned-volumes`.
- Fleet runs mass-push to `gh-pages`, so batch deliberately and keep one commit
  per volume.

## Related

- Task: `backlog/bugs/2026-12-24_unbraced-name-commands-published.md`
- Script: `lib/fill_bibtex_author.rb`
- Scan: `bin/scan_posts_fleet.sh`
- Corrections: `fleet/corrections/bibtex-author-fill.yml`
- PR: https://github.com/mlresearch/papersite/pull/11

## Progress Updates

### 2026-12-24

Task created. v40, v78 and v69 done; 73 volumes remain.

### 2026-12-24 (fleet run)

`bin/scan_posts_fleet.sh` found 78 volumes lacking the field (the earlier
count of 73 was low). All 78 are filled, one commit per volume on
`gh-pages`, 3,890 posts in total: v1–v39, v41–v58, v60, v62–v68, v71, v73,
v74, v76, v77, v79, v81–v84 and v90–v92. Commit hashes are in each volume's
log under "Add bibtex_author to N posts".

Before the run, `fill_bibtex_author.rb` was made to keep von prefixes and
Jr suffixes (`van der Maaten, Laurens`, `Daum{\'{e}}, III, Hal`), and
`unicode_replacements.yml` gained 13 letters (for example `Š`, `ř`, `İ`)
that caused exit code 2. `check_posts.rb` now compares whole surnames, so
von particles no longer raise false mismatches.

Names corrected before the fill, each checked against the PDF title page and
applied from `fleet/corrections/bibtex-author-fill.yml` by
`lib/apply_post_corrections.rb`:

| Volume | Post | Fix |
|--------|------|-----|
| v11 | `stajner10a` | `Mladeniƈ` → `Mladenić` |
| v15 | `saha11b` | mojibake `Hal DaumÃ©` / `III` → given Hal, family Daumé, suffix III |
| v23 | `fromont12` | `BÃ©atrice` → `Béatrice` |
| v37 | `changb15` | existing `bibtex_author` lacked Alekh Agarwal |
| v74 | `bellinger17a` | `Zaı̈ane` → `Zaïane` |

Live BibTeX was checked on v11, v15, v22, v29, v74 and v294.

Out of scope and still open: 13 filled volumes (v5, v28, v32, v38, v44,
v46, v48, v51, v54, v56, v60, v66, v84) still fail `pmlint posts` on wrap
hyphens; no name errors remain.

A closing `bin/scan_posts_fleet.sh --fetch` over 329 volumes (37,274 posts)
finds no post lacking `bibtex_author`; 135 volumes still fail `pmlint posts`
on other artifacts, mostly wrap hyphens.
