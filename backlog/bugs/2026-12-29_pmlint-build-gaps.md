---
id: "2026-12-29_pmlint-build-gaps"
title: "pmlint passes volumes that create_volume.rb refuses or builds incompletely"
status: "Completed"
priority: "High"
created: "2026-12-29"
last_updated: "2026-12-29"
category: "bugs"
related_cips: []
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- pmlint
- check_volume
- create_volume
- authors
- unicode
- pdf
---

# Task: pmlint passes volumes that create_volume.rb refuses or builds incompletely

## Description

`pmlint --check` reported no errors for v357. A trial build then stopped on eight
Unicode characters with no mapping. Once those were mapped, it left out 2 of the
75 papers with only a warning and exit status 0.

The two papers had a comma in place of ` and ` between authors, e.g.
`Perreault, Vincent, Labib, Richard and Hertz, Alain`. bibtex-ruby returns an
empty author list for a name with three or more commas, and `extractpapers`
skipped any entry with no authors. As with invalid keys
(`2026-08-19_create-volume-fail-on-invalid-keys`), a missing paper is worse than
a failed run.

Nothing compared the PDFs with the bib either, so a header with the volume number
of an earlier year, or a wrong page range, would go unnoticed.

## Acceptance Criteria

- [x] `check_volume.rb` reports a name with more than two commas, or with two
      that are not `von Last, Jr, First` or `Name,,`
- [x] `create_volume.rb` exits non-zero and names every entry with a missing or
      malformed author field, before moving PDFs or writing posts
- [x] `pmlint --check` lists every character with no entry in
      `unicode_replacements.yml`, with its location
- [x] `pmlint --check` warns when a PDF's PMLR header names another volume or its
      page count disagrees with `pages`, and skips this with a warning when no
      extractor is installed
- [x] `create_volume.rb` and `create_reissue.rb` stop when the Unicode conversion
      fails, even if a `*_clean.bib` from an earlier run exists
- [x] Regression tests in `test/` and `tests/`; README check table updated

## Implementation Notes

- **Two commas.** The middle part must be a suffix (`Jr`, `Sr`, `III`, …). Of
  about 109,000 names in published `bibtex_author` fields, the only valid forms
  with two commas were `III`, `IV`, `Jr.` and `Name,,`. Roman numerals must be
  upper case, because `Xi` and `Vi` are given names.
- **PDF text.** Poppler or Ghostscript is used if already installed. Most TeX
  distributions include Ghostscript, so no gem or package is added for editors.
- **Warnings, not errors** for PDFs, since the text layer is not always reliable.
- **Stamped headers.** Most v357 PDFs have the corrected header drawn over the
  original, which is hidden but still in the text. A PDF passes if any header
  names the right volume; the hidden one is mentioned without a warning.
- `tidy_bib_unicode.rb --strict` also names every missing character now, instead
  of stopping at the first.

## Related

- `lib/bibtex_names.rb`, `lib/unicode_replacements.rb`, `lib/pdf_first_page.rb`
- `2026-08-19_create-volume-fail-on-invalid-keys`
- `2026-10-04_document-mononym-authors`
- REQ-0003 (BibTeX validation prevents pipeline failures)

## Progress Updates

### 2026-12-29

Implemented with tests. Checked against the original v357 submission: both author
fields and all eight characters are reported in one run, the build names both
papers, and three page ranges are one page too long.

Also fixed: a failed Unicode conversion was ignored when an old `*_clean.bib` was
present, so the volume was built from the old file.
