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

Found afterwards by the fleet `_posts` scan (327 published volumes, 37,192
posts), which catches names the bib scan could not see:

| Volume | Post | Live before | Fix | Commit |
|---|---|---|---|---|
| v40 | `Goix15` | `Clémen\ccon` | Clémençon (display only; no `bibtex_author` in this format) | `57da0f9` |
| v78 | `klimek17a` | `Mi\loś` | Miłoś (display only) | `29321b3` |
| v100 | `b-iy-ik20a` | `B\iy\ik`; slug `b-iy-ik20a` | `B{\i}y{\i}k` / Bıyık; slug renamed `biyik20a` (PDF, supplement and post via `git mv`) | `7614f8d` |
| v178 | `assadi22a` | `\Lącki` | Łącki (display; `bibtex_author` was already valid) | `e04d712` |
| v180 | `gupta22a` | `\Matthew Lease` | Matthew, in display and `bibtex_author` | `138139e` |
| v215 | `bilkova23a` | `bibtex_author` `B\'\ilkov\'a`; `id: bi-lkova23a`; display `Bı́lková` (dotless i plus combining accent) | `B{\'\i}lkov{\'a}`, Bílková, `id: bilkova23a` | `a6f6c4b` |
| v244 | `poonia24a` | `Ze\vcević`; `bibtex_author` `Ze\v{}cevi\'c` (caron over nothing) | Zečević; `Ze{\v{c}}evi{\'c}` | `746dcb8` |
| v283 | `henzinger25a` | `\DJor\dje Žikelić` | Đorđe | `d0b4cd2` |
| v306 | `wilson26b` | `Gu\dhrún Fjóla Gu\dhmundsdóttir` | Guðrún Fjóla Guðmundsdóttir | `c4e8d82` |

- v337 `rocchi26a` (`\text{ò}` in the submitted bib) was already corrected
  on `gh-pages`; no change.
- Old URLs are unchanged for the first seven older volumes; v358 and v100
  had their slugs renamed (old URLs now return 404).
- v196 `myers22a` had a pre-existing PDF wrap hyphen in its abstract
  ("Topo- logical"), joined with `pmlint posts --fix` (`7aa0e01`). Two other
  v196 posts (`finkelshtein22a`, `ben-shaul22a`) still fail `pmlint posts`:
  the authors typed `word- word` as a dash, so joining would be wrong.
  That is an editorial change and a linter limitation, not a name defect.
- v40 `Goix15` still fails `pmlint posts` on "missing section" (the volume
  declares sections; the 2015 post has none). Unrelated and pre-existing.
- The bib scan read only the earliest submitted bib per repository, so it
  missed these nine. The fleet `_posts` scan closed that gap, and the same
  check now lives in `pmlint posts` (`check_name_commands`) so any future
  published post with this defect fails lint.
- `pmlint posts` folding gained `\dh`, `\dj`, `\th`, `\ng` (and capitals):
  without them a correct v283/v306 pair (`Gu{\dh}r\'{u}n` vs `Guðrún`)
  failed the author/`bibtex_author` consistency check.

## Related

- CIP: [000C](../../cip/cip000C.md)
- Volumes: mlresearch/v358, v228, v232, v220, v201, v69, v196, v337, v40, v78, v100, v178, v180, v215, v244, v283, v306

## Progress Updates

### 2026-12-24

Task created and completed in the same session. v358 fixed and renamed after
the editor spotted the citation line; the CIP-000C intake check written;
the historical scan run, false positives removed from the allow-list; seven
volumes corrected and verified live.

Later the same day: the fleet `_posts` re-lint (327 published volumes, 37,192
posts) found nine more affected volumes, which the bib scan had missed. All
nine corrected and verified live; v100's slug renamed. `pmlint posts` now
rejects raw LaTeX in display names and unrecognised control words in
`bibtex_author`, and a rescan finds no remaining hits.
