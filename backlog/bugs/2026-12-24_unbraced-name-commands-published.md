---
id: "2026-12-24_unbraced-name-commands-published"
title: "Published author names show raw LaTeX from unbraced special-letter commands"
status: "Completed"
priority: "High"
created: "2026-12-24"
last_updated: "2026-12-24"
category: "bugs"
related_cips: ["000C"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- bugs
- author-names
- bibtex
- gh-pages
---

# Task: Published author names show raw LaTeX from unbraced special-letter commands

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

v358 (AutoML 2026) was published on 2026-12-24 with the citation line
`Aleksandra P\lońska, Piotr P\loński`. The submitted bib had `P\lo\'nska`:
TeX reads `\lo` as one unknown command, so the conversion left the raw
command in `family` and the filestub became `p-lonska26a`.

Scanning the earliest submitted bib of 328 volume repositories with the
CIP-000C check found the same class of error in seven more published
volumes. We checked each live page and corrected the posts on `gh-pages`.

## Acceptance Criteria

- [x] v358 names render as Płońska / Płoński; `bibtex_author` is `P{\l}o{\'n}ska`
- [x] v358 slug renamed `p-lonska26a` → `plonska26a` (PDF on `main` and post on `gh-pages`, both via `git mv`)
- [x] Each affected published volume checked on the live site and fixed where wrong
- [x] `pmlint posts --check --changed` passes on every corrected post (v196 aside: pre-existing wrap hyphen, below)
- [x] Live `citation_author` metadata verified after each Pages build

## Implementation Notes

Published posts corrected on `gh-pages` (display `family`/`given` and
`bibtex_author` together, so `check_posts` still matches them):

| Volume | Post | Live before | Fix | Commit |
|---|---|---|---|---|
| v358 | `plonska26a` | `P\lońska`, `P\loński` | `P{\l}o{\'n}ska`; slug renamed | `c7e6c19`, `a06682e` |
| v228 | `li24a` | `Anders S\ogaard` | `S{\o}gaard` / Søgaard | `c69534d` |
| v232 | `kessler23a` | `Piotr Mi\loś`, `MichałPaweł` | `Mi{\l}o{\'s}`, `Micha{\l} Pawe{\l}` | `007c7e7` |
| v220 | `yip23a` | `Ond\vrej Podsztavek` | `Ond\v{r}ej` / Ondřej | `81d5270` |
| v201 | `raj23a` | `Umut Şim\scekli` | `\c{S}im\c{s}ekli` / Şimşekli | `7431420` |
| v69 | `pereira17a` | `Alexandre Mendon\ca` | Mendonça (no `bibtex_author` in this older post format) | `c077761` |
| v196 | `myers22a` | display correct | `bibtex_author` `S\oren` → `S{\o}ren` | `c678e68` |
| v337 | `you26a` | display correct | `bibtex_author` `\text{\c{C}}` → `{\c{C}}` | `5a8f6c3` |

- v337 `rocchi26a` (`\text{ò}` in the submitted bib) was already corrected
  on `gh-pages`; no change.
- Old URLs are unchanged for the seven older volumes; only v358, published
  minutes earlier, had its slug renamed.
- v196 `myers22a` still fails `pmlint posts` on a pre-existing PDF wrap
  hyphen in its abstract ("Topo- logical"). It predates this fix and is
  left for a separate change.
- The scan read only the earliest submitted bib per repository, so names
  added or edited later in a volume's history are not covered. A `_posts`
  scan across the fleet would close that gap (tracked in CIP-000C).

## Related

- CIP: [000C](../../cip/cip000C.md)
- Volumes: mlresearch/v358, v228, v232, v220, v201, v69, v196, v337

## Progress Updates

### 2026-12-24

Task created and completed in the same session. v358 fixed and renamed after
the editor spotted the citation line; the CIP-000C intake check written;
the historical scan run, false positives removed from the allow-list; seven
volumes corrected and verified live.
