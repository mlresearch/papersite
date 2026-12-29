---
id: "2026-12-25_carriage-returns-in-abstracts"
title: "Carriage returns stranded in published abstracts by bibtex-ruby on CRLF .bib files"
status: "Completed"
priority: "Medium"
created: "2026-12-25"
last_updated: "2026-12-29"
category: "bugs"
related_cips: ["000D"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- data-integrity
- citeproc
- bibtex
---

# Task: Carriage returns stranded in published abstracts by bibtex-ruby on CRLF .bib files

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

A scan of the local volume checkouts on 2026-12-25 found 307 of 30,299
post abstracts containing a carriage return (`U+000D`) after YAML parsing
(concentrated in volumes whose `.bib` was submitted with Windows CRLF line
endings, such as `v189`, `v204`, `v138`, and `v105`).

Root cause traced to `lib/mlresearch.rb` + `bibtex-ruby`:

1. `lib/mlresearch.rb` reads the `.bib` file in binary mode
   (`File.open(bib_file, "rb")`), preserving raw `\r\n` bytes.
2. `BibTeX.parse` defaults to `strip: true`, which executes
   `value[1].gsub!(/\n\s*/, ' ')` in `bibtex-ruby`'s `lib/bibtex/lexer.rb:154`.
3. On a CRLF line break (`"word1\r\nword2"`), `/\n\s*/` consumes `\n` (and
   any trailing `\r\n` on a blank line) while leaving the first `\r`
   stranded immediately before the replacement space (`"word1\r word2"`).

Until now those stranded `\r` bytes were hidden in `citeproc.yaml`: the
theme emitted abstracts inside single-quoted YAML scalars with literal line
breaks, and YAML 1.1 folds `\r` to a space alongside `\n`. Under the
[citeproc quoting fix](2026-12-25_citeproc-yaml-unquoted-names.md),
`jsonify` emits `\r` as a `\r` escape so downstream parsers receive literal
carriage returns. Liquid cannot express `\r` in a string literal and GitHub
Pages runs no custom plugins, so both intake normalization and fleet cleanup
belong in `papersite`.

## Acceptance Criteria

- [x] `papersite` normalizes `\r\n` and lone `\r` to `\n` when reading `.bib`
      files before `BibTeX.parse` (landed in `7fe9429`, PR #13).
- [x] `check_posts.rb` flags stray `\r` in post front matter strings and
      `tidy_posts.rb` (`pmlint posts --fix`) removes `\r` escapes safely
      (landed in `7fe9429`; `v189` cleaned in `66a1521`).
- [x] Remaining 23 published volumes carrying `\r` escapes (`v58, v60, v73,
      v83, v87, v95, v96, v98, v105, v118, v129, v138, v160, v172, v184,
      v203, v204, v223, v245, v260, v294, v295, v307`, noted in
      `2026-12-24_posts-text-artifacts-in-sectioned-volumes`) cleaned in a
      scripted, reviewable pass coordinated with the
      [CIP-000D](../../cip/cip000D.md) retrospective pass so affected volumes
      are touched once rather than twice.

## Implementation Notes

- Search parsed YAML front matter rather than raw post files: raw substring
  searches for `\r` match LaTeX commands such as `\rho` and `\right`.
- Because `"word1\r word2"` already has the space injected by `bibtex-ruby`
  immediately after `\r`, stripping `\r` must collapse `\r ` to `' '` (not
  `'  '`) — or better, re-derive from the original `.bib` where the post is
  otherwise unedited (see CIP-000D).

## Related

- CIP: `000D`
- Bug: `2026-12-25_citeproc-yaml-unquoted-names`

## Progress Updates

### 2026-12-25

Task created after the citeproc quoting fix exposed the issue, then updated
once we traced the stranded `\r` bytes to `File.open(..., "rb")` combined
with `bibtex-ruby`'s `gsub!(/\n\s*/, ' ')` on CRLF `.bib` inputs. Multi-paragraph
entries in `v58`, `v60`, `v83`, `v98`, `v105`, and `v307` had `\r` cleaned
during the `CIP-000D` pass; single-paragraph `\r` entries across the 23
volumes remain ready for `pmlint posts --fix`.

### 2026-12-29

Closed. Parsing the front matter of every post on `origin/gh-pages` found no
carriage returns in any of the 23 volumes. The same scan finds them in
revisions from before the clean-up (43 posts in `v204`, 23 in `v138`, 14 in
`v105`). The 25 published volumes without a local clone have none either.
