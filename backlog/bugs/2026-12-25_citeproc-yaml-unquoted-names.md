---
id: "2026-12-25_citeproc-yaml-unquoted-names"
title: "citeproc.yaml renders surnames like 'No' as booleans"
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
- citeproc
- jekyll-theme
---

# Task: citeproc.yaml renders surnames like 'No' as booleans

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

The `mlresearch/jekyll-theme` template `assets/bib/citeproc.yaml` emitted
author and editor name parts unquoted (`family: {{ person.family }}`).
papersite writes post front matter correctly (Ruby's `to_yaml` gives
`family: 'No'`), but the theme re-emits it as `family: No`, which YAML 1.1
parsers (PyYAML, Psych) load as the boolean `false`. The same applies to
`Yes`, `True`, `On`, `Off`, `Null`, `~` and numeric-looking names, and a
name beginning with `@` or containing `: ` makes the file unparseable.

Text fields (`title`, `abstract`, `note`, `container-title`, `publisher`)
were single-quoted with `replace: "'", "''"`, which handles apostrophes but
not control characters (the cause of
[2026-09-24_v316-citeproc-yaml-control-character](2026-09-24_v316-citeproc-yaml-control-character.md)).
`series` was quoted without escaping and `address` not quoted at all.

Live survey on 2026-12-25 (`test_citeproc_yaml_names_are_strings`):

| Volume | Non-string name parts |
|--------|-----------------------|
| v139 | 1 × `family: false` |
| v151 | 1 × `family: false` |
| v162 | 2 × `family: false` |
| v235 | 1 × `family: false` |
| v267 | 1 × `family: false` |
| v306 | 4 × `family: false` |
| v356 | 1 × `family: false` |
| r13 | 1 × `family: 1989` |

The `r13` case is a year in the family-name position, which suggests a
malformed BibTeX author field rather than (only) a quoting problem.

## Acceptance Criteria

- [x] Theme template emits every string field via `| jsonify`, so values
      are always double-quoted with JSON escapes (a subset of YAML
      double-quoted scalars). Branch `fix-citeproc-yaml-quoting` in
      `jekyll-theme`.
- [x] Offline regression test `tests/python/test_citeproc_template.py`
      renders the template with Jekyll against a fixture post and checks
      names such as `No`, `True`, `Null`, `@Off` and a control character
      round-trip as strings, and that wrapped lines fold while paragraph
      breaks survive. Passes on the fixed template; fails on the `master`
      template.
- [x] Live test `test_citeproc_yaml_names_are_strings` added to
      `tests/python/test_citeproc_yaml.py`.
- [x] Theme branch reviewed, merged and pushed (`bd6fc9c`, `8fb1fd3` on
      `jekyll-theme` `master`); `test_citeproc_yaml_names_are_strings` passes
      live for all seven `family: false` volumes (`v139`, `v151`, `v162`,
      `v235`, `v267`, `v306`, `v356`) after GitHub Pages rebuilds.
- [x] `r13` author with `family: 1989` corrected in
      `_posts/2015-07-12-198915a.md` on `gh-pages` (`e212936`); live test
      passes after the Pages rebuild.

## Implementation Notes

- Line breaks in `abstract` and `note` are folded before `jsonify`: a single
  `\n` (a wrapped line) becomes a space and a blank line (a paragraph break)
  is kept as `\n\n`, as in Markdown. The old single-quoted output folded
  wrapped lines the same way but reduced a paragraph break to a single
  `\n`. Line breaks in `title` become spaces. Of 30,299 local abstracts, 18
  contain wrapped lines and 2 contain paragraph breaks (v172, v247).
- Carriage returns are not folded because Liquid cannot express `\r`; see
  [2026-12-25_carriage-returns-in-abstracts](2026-12-25_carriage-returns-in-abstracts.md).
- `title`, `container-title` and `publisher` use `default: ""` before
  `jsonify` so a missing value still renders as an empty string rather
  than `null`, matching the old output.
- Because volumes load the theme via `remote_theme`, merging to the theme's
  `master` changes every volume's `citeproc.yaml` at its next Pages build;
  no per-volume edits are needed.

## Related

- Test: `tests/python/test_citeproc_template.py`
- Test: `tests/python/test_citeproc_yaml.py`
- Related bug: `2026-09-24_v316-citeproc-yaml-control-character`

## Progress Updates

### 2026-12-25

Task created. Theme fix (`bd6fc9c`, `8fb1fd3`) merged and pushed to
`mlresearch/jekyll-theme` `master`. Triggered GitHub Pages rebuilds on all
seven `family: false` volumes (`v139`, `v151`, `v162`, `v235`, `v267`, `v306`,
`v356`) and verified 14/14 live tests pass in `test_citeproc_yaml.py`. The
`r13` author entry was then corrected on `gh-pages` (`e212936`) and its live
test passes, so the task is Completed.
