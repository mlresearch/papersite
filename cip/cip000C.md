---
author: "Neil D. Lawrence"
created: "2026-12-24"
id: "000C"
last_updated: "2026-12-24"
status: "Closed"
compressed: true
related_requirements: []
related_cips: ["0006", "0008", "0009"]
tags:
- cip
- check-volume
- data-integrity
- bibtex
- author-names
title: "Reject unbraced special-letter commands in author and editor names at intake"
---

# CIP-000C: Reject unbraced special-letter commands in author and editor names at intake

## Status

- [x] Proposed
- [x] Accepted
- [x] In Progress
- [x] Implemented
- [x] Closed
- [ ] Rejected
- [ ] Deferred

## Summary

We add a check to `lib/check_volume.rb` that rejects LaTeX control words in
`author` and `editor` fields that cannot appear in a person's name. The
target is an unbraced special-letter command such as `P\lo\'nska`. TeX reads
`\lo` as a single unknown command rather than `\l` followed by `o`, so the
command survives conversion and appears on the published site as
`P\lońska`. The check reports the entry, the offending word and the braced
form to use (`{\l}o`), and blocks publication like the other intake errors.

## Motivation

v358 (AutoML 2026) passed `pmlint --check` and was published with
`Aleksandra P\lońska, Piotr P\loński` in the citation line. The source bib
had `P\lo\'nska`. The same defect also broke the paper's address: the
filestub came out as `p-lonska26a`, and we renamed it to `plonska26a` after
publication.

No existing check covered this. The author-name check tests structure
(commas, capitalisation), not LaTeX validity, and `pmlint posts` only runs
after publication. Running the new check over the earliest submitted bib of
328 volume repositories found the same class of error in seven published
volumes (see the backlog task below). Every one reached the site, and five
showed the raw command to readers. This fits the "data integrity over
convenience" tenet: the submitted BibTeX is the earliest point at which an
editor can fix the name, before conversion and before the URL is fixed.

## Detailed Description

`check_name_control_sequences` walks each `author`/`editor` field (a shared
`each_name_field` helper uses the same bounded brace walk as
`check_author_names`). Inside each field it:

1. Removes math spans (`$...$`), so `C$\hat{a}$mara` is not flagged.
2. Collects every control word `\[A-Za-z]+` not preceded by a backslash.
3. Accepts words in `NAME_CONTROL_WORDS`: the special letters (`\l`, `\o`,
   `\ss`, `\aa`, `\ae`, `\oe`, `\i`, `\j`, `\dh`, `\th`, `\ng`, `\dj` and
   their capitals), the accent commands (`\c`, `\v`, `\H`, `\u`, `\k`,
   `\r`, `\b`, `\d`, `\t`) and apostrophe commands (`\textquotesingle`, …).
4. Reports anything else as an error. When the word starts with a
   special-letter command (`\lo`, `\ssens`, `\ogaard`), the message suggests
   the braced form (`{\l}o`, `{\ss}ens`, `{\o}gaard`).

The check accepts single-character accent commands (`\'`, `\"`, `\.`)
without inspection, because they cannot absorb following letters.

### Alternatives considered

- **Auto-fixing in `tidy_bibtex --fix`.** The intended split is not always
  recoverable: `\s{c}` (v201) was meant to be `\c{s}`, and `\text{ò}` (v337)
  was meant to be `\`{o}`. Following CIP-0006, the check forces a human to
  review the name rather than guessing.
- **Allow-listing only exact v358 strings.** This would not have caught the
  other seven volumes.

## Implementation Plan

1. Add `check_name_control_sequences` and `each_name_field` to
   `lib/check_volume.rb`, called after `check_author_names`, and document it
   as check 16 in the header list.
2. Add the synthetic fixture `tests/fixtures/name_control_sequences/` with
   two failing entries and one entry of valid forms taken from real volumes.
3. Add assertions to `tests/test_check_volume.sh`, confirm they fail before
   the check exists and pass after it.
4. Scan historical submitted bibs for false positives, extend the allow-list
   and fixture for each valid form found, and rescan.
5. Correct the published posts that the scan found broken.

## Backward Compatibility

The check only adds a failure mode at intake. Already-published volumes are
unaffected unless re-linted with `pmlint --check --force`. Submissions that
use braced commands (`P{\l}o{\'n}ska`) or Unicode names (`Płońska`) pass.

## Testing Strategy

- `tests/test_check_volume.sh`: eight new assertions. They cover detection
  and the suggested brace for `\lo` and `\ssens`, no flag for abstract text,
  valid name forms or the proceedings editor, and a non-zero exit. The suite
  passes 96 of 96.
- The v358 bib as submitted (`mlresearch/v358@6d22228`) now fails with
  `[plonska26a] author: unrecognised LaTeX control sequence '\lo' — brace the
  command: '{\l}o'`. Before the check, it exited 0.
- A false-positive scan over the earliest submitted bib from 328 volume
  repositories first reported 11 volumes. Four were valid forms (`\dh` twice,
  `\textquotesingle`, `$\hat{a}$`). We added those to the allow-list and the
  fixture; the rescan reported only the seven real errors.

## Related Requirements

None yet. A candidate requirement: "Author and editor names render on the
site exactly as the authors intend; malformed name markup is rejected at
intake."

## Implementation Status

- [x] `check_name_control_sequences` and `each_name_field` in `lib/check_volume.rb`
- [x] `tests/fixtures/name_control_sequences/` fixture and test assertions
- [x] False-positive scan over historical bibs; allow-list extended
- [x] v358 post fixed and slug renamed to `plonska26a`
- [x] Seven other published volumes corrected on `gh-pages`
- [x] README checks table row and `bibtex_author` bracing note (compression)
- [x] Fleet `_posts` re-lint (327 volumes, 37,192 posts): nine further volumes found and corrected (see backlog task)
- [x] `pmlint posts` rejects raw LaTeX in display names and unrecognised control words in `bibtex_author`; allow-list shared with intake in `lib/text_field_artifacts.rb`
- [x] `pmlint posts` folding handles `\dh \dj \th \ng` so correct names pass author/`bibtex_author` consistency
- [x] Fleet follow-ups ([PR #11](https://github.com/mlresearch/papersite/pull/11)): `bibtex_author` filled in the 78 volumes lacking it, and the 19 sectioned volumes cleared of text artifacts; corrections recorded in `fleet/corrections/` and applied by `lib/apply_post_corrections.rb` (see the two backlog tasks below)
- [x] Fleet `pmlint posts` to zero ([PR #14](https://github.com/mlresearch/papersite/pull/14)): all 329 published volumes pass. Carriage returns, ligatures, wrap hyphens and dotless-i accents are repaired by `tidy_posts --only KIND`. Escapes, names and mojibake are repaired by PDF-checked entries in `fleet/corrections/posts-text-artifacts.yml`. A new mojibake check (Latin-1 misreads, dotless i with a combining accent, U+FFFD) covers both `pmlint posts` and intake (see `backlog/bugs/2026-12-24_fleet-pmlint-posts-failures.md`)

## References

- `backlog/bugs/2026-12-24_unbraced-name-commands-published.md`
- `backlog/features/2026-12-24_fill-bibtex-author-fleet.md`
- `backlog/bugs/2026-12-24_posts-text-artifacts-in-sectioned-volumes.md`
- `backlog/bugs/2026-12-24_fleet-pmlint-posts-failures.md`
- `lib/check_volume.rb`, `tests/test_check_volume.sh`, `tests/README.md`
- CIP-0006 (intake rejection of non-printable characters): same "reject at intake, human fixes" design
- `mlresearch/v358` commits `6d22228` (bib as submitted), `c7e6c19` (name fix), `70aa54f` and `a06682e` (slug rename)
