---
id: "2026-12-25_v65-locatelli-author-metadata"
title: "v65 locatelli andrea17a has malformed authors and a space in its id and PDF path"
status: "Completed"
priority: "Medium"
created: "2026-12-25"
last_updated: "2026-12-25"
category: "bugs"
related_cips: []
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- data-integrity
- authors
- v65
---

# Task: v65 locatelli andrea17a has malformed authors and a space in its id and PDF path

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

The intake `colt2017.bib` (`v65` commit `3ffd87a`) gives the authors of
"Adaptivity to Noise Parameters in Nonparametric Active Learning" (pp.
1383–1416) without surname commas:

```
author = {Locatelli Andrea, Carpentier Alexandra and Kpotufe Samory},
```

BibTeX reads the first comma as a surname/given-name separator, so the
generated post `_posts/2017-06-18-locatelli andrea17a.md` on `gh-pages` has:

- two authors instead of three: `family: Locatelli Andrea, given: Carpentier
  Alexandra` and `family: Samory, given: Kpotufe` (the authors are Andrea
  Locatelli, Alexandra Carpentier and Samory Kpotufe);
- `bibtex_author: Locatelli Andrea, Carpentier Alexandra and Samory, Kpotufe`;
- `id: locatelli andrea17a`, derived from the malformed first surname, so the
  PDF lives at `locatelli andrea17a/locatelli andrea17a.pdf` (a path with a
  space) and the paper page is served as `locatelli-andrea17a.html`.

These errors propagate to `citeproc.yaml`, BibTeX/RIS/EndNote exports and
Google Scholar `citation_author` meta tags.

## Acceptance Criteria

- [x] `author` and `bibtex_author` list the three authors correctly
      (`Locatelli, Andrea and Carpentier, Alexandra and Kpotufe, Samory`),
      `v65` `gh-pages` `3081a44`.
- [x] Rename the id to `locatelli17a`, move the post and PDF with `git mv`,
      update `pdf`, and keep the old page URL `locatelli-andrea17a.html` and
      PDF URL working, since Google Scholar, DBLP and citing papers link to
      them. `v65` `gh-pages` `92ad066`.
- [x] Post passes `pmlint posts --check`; the live page's `citation_author`
      tags and `citeproc.yaml` show three correct authors.

## Implementation Notes

- The abstract was already restored in `c74701e` (see
  [2026-12-25_v65-abstract-brace-stripping](2026-12-25_v65-abstract-brace-stripping.md));
  this task covers author metadata and the id only.
- `copyright/Locatelli17Permission.pdf` is unaffected.
- A quick check of other pre-2018 volumes for author fields without surname
  commas (ids containing spaces are a cheap signal) may find similar cases.

## Related

- Bug: `2026-12-25_v65-abstract-brace-stripping`

## Progress Updates

### 2026-12-25

Task created with Proposed status while checking `locatelli andrea17a`
individually during the `v65` abstract restoration.

Fixed the authors in `3081a44`, changing only `author` and `bibtex_author`
(checked by re-parsing the front matter). Verified live after the Pages
rebuild. The id, page URL (`locatelli-andrea17a.html`) and PDF path are
unchanged pending a decision on renaming.

Renamed the id to `locatelli17a` in `92ad066`. The post and PDF were moved
with `git mv`; only `id`, `pdf` and the new `redirect_from` key changed in
the front matter (checked by re-parsing). `_config.yml` now loads
`jekyll-redirect-from` (bundled with `github-pages`), so
`locatelli-andrea17a.html` is a meta-refresh page with a canonical link to
`locatelli17a.html`. A redirect page cannot stand in for a PDF, so an
identical copy stays at `locatelli andrea17a/locatelli andrea17a.pdf`.
Verified live: both pages and both PDF URLs return 200, the old page
redirects, and the index and `citeproc.yaml` use `locatelli17a`. This is
the first fleet volume to use `redirect_from`.
