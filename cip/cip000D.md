---
author: "Neil D. Lawrence"
created: "2026-12-25"
id: "000D"
last_updated: "2026-12-25"
status: "Implemented"
compressed: false
related_requirements: ["0003"]
related_cips: ["0003", "0008", "0009"]
tags:
- cip
- bibtex
- abstracts
- jekyll-theme
- citeproc
- data-integrity
- retrospective
title: "Preserve paragraph breaks in abstracts across intake, theme rendering, and retrospective restoration"
---

# CIP-000D: Preserve paragraph breaks in abstracts across intake, theme rendering, and retrospective restoration

## Status

- [x] Proposed
- [x] Accepted
- [x] In Progress
- [x] Implemented
- [ ] Closed
- [ ] Rejected
- [ ] Deferred

## Summary

`papersite` currently loses every paragraph break (`\n\n` or `\par`) in
submitted BibTeX abstracts during volume creation, and strands `\r` bytes
whenever a `.bib` file uses Windows CRLF line endings. Both defects stem from
`bibtex-ruby`'s default lexer option `strip: true`, which runs
`gsub!(/\n\s*/, ' ')` across string literals.

We propose a coordinated three-part change:

1. **Intake (`papersite`)**: normalize line endings (`\r\n` and `\r` → `\n`)
   before parsing, parse `.bib` entries with `strip: false`, keep legacy
   single-line folding on non-prose fields (`title`, `booktitle`, `pages`, …),
   and fold single line wraps to spaces while preserving paragraph breaks
   (blank lines and `\par`) as `\n\n` in `abstract` (and `note`).
2. **Rendering and feeds (`mlresearch/jekyll-theme`)**: render `\n\n` in
   `_includes/paper_abstract.html` as `<p>…</p>` paragraphs without running
   kramdown over MathJax math, preserve `\n\n` in `citeproc.yaml` and
   BibTeX export, and fold newlines to spaces in line-oriented exports
   (`ris_entry`, `endnote_entry`, Open Graph `<meta>`).
3. **Retrospective restoration (published fleet)**: recover paragraph breaks
   (and remove stranded `\r` bytes) across existing published volumes from
   each volume repository's original `.bib` in Git history, using a
   zero-clobber algorithm that preserves post-publication `gh-pages` edits.

## Motivation

Inspecting 30,299 published post abstracts across local volume checkouts on
2026-12-25 revealed only two abstracts with paragraph breaks (`v172` and
`v247`), 18 with single newlines, and 307 containing literal `\r` characters.
Checking just 20 `.bib` files currently checked out on `main` showed 15
multi-paragraph abstracts across four volumes (`v167`, `v189`, `v284`,
`v305`) — for example separating problem statement, method, and code-release
paragraphs.

Tracing `lib/mlresearch.rb` through `bibtex-ruby` (`lib/bibtex/lexer.rb:154`)
explained all three numbers:

- `BibTeX.parse` defaults to `strip: true`, executing
  `value[1].gsub!(/\n\s*/, ' ')` on every `:CONTENT` and `:STRING_LITERAL`
  chunk. Because `\s*` matches `\n`, any blank line `\n\n` collapses to a
  single space `' '`. The only two published posts with `\n\n` acquired them
  when editors later hand-edited `_posts/*.md` directly on `gh-pages`.
- `lib/mlresearch.rb` opens `.bib` files with `File.open(bib_file, "rb")`.
  When an author or proceedings chair submits a CRLF `.bib` file,
  `gsub!(/\n\s*/, ' ')` consumes `\n` (and any following `\r\n` on a blank
  line) while leaving the leading `\r` stranded before the replacement space
  (`"word1\r word2"`).

Flattening multi-paragraph abstracts discards author-intended structure on the
paper landing page, in `citeproc.yaml`, and in downloadable BibTeX, while
stranding `\r` pollutes downstream YAML/JSON consumers. Fixing this cleanly
aligns with `data-integrity-over-convenience`,
`reproducible-auditable-pipeline`, and `surgical-changes-preserve-history`.

## Detailed Description

### 1. Intake pipeline (`papersite`)

#### Line-ending normalization and lint gate (already on `main`)

PR #13 (`7fe9429`) already normalized `\r\n` and `\r` → `\n` when reading
`.bib` files in `lib/mlresearch.rb`, flagged CR in parsed values in
`lib/check_posts.rb`, and added `PostsTidy.remove_cr_escapes` (`pmlint posts --fix`)
in `lib/tidy_posts.rb`. `fold_paragraphs` and `fold_line_wraps` additionally
normalize `\r\n?` → `\n` defensively when called directly.

#### Paragraph-preserving whitespace folding

Pass `strip: false` to `BibTeX.parse(contents, strip: false)`. `bibtex-ruby`
uses `strip` solely in `Lexer#strip_line_breaks?` (`lexer.rb:146-154`); name
parsing (`BibTeX::Names`) already normalizes internal whitespace. Operating on
the assembled field string after `BibTeX.parse` also avoids a lexer boundary
edge case where a blank line immediately follows a closing brace (`{math}.\n\nNext`).

In `bibtohash`, apply explicit per-field whitespace normalization:

- **Prose fields (`abstract`, `note`)** — `fold_paragraphs(text)`:
  1. Normalize `\r\n?` → `\n` (defensive if called directly).
  2. Convert explicit `\par` commands (`/[ \t]*\\par(?![a-zA-Z])[ \t\n]*/`) and
     one or more blank lines (`/[ \t]*\n(?:[ \t]*\n)+[ \t]*/`) into a canonical
     paragraph break `"\n\n"`.
  3. Fold remaining single line breaks (`/[ \t]*\n[ \t]*/`) into a single
     space `' '`.
  4. `strip` leading and trailing whitespace.
- **All other string fields (`title`, `booktitle`, `series`, `address`,
  `pages`, …)** — `fold_line_wraps(text)`:
  `text.gsub(/\r\n?/, "\n").gsub(/\n\s*/, ' ').strip`, matching legacy
  `strip: true` behavior byte-for-byte on LF inputs.

#### YAML emission (`to_yaml`)

When `ha['abstract']` contains `"\n\n"`, Psych emits a block literal scalar
(`abstract: |` or `abstract: |-`) with readable paragraphs in `_posts/*.md`,
matching hand-edited posts such as `v172/_posts/2022-12-04-camarasa22a.md`.
Single-paragraph abstracts continue to emit as before.

#### Lint gate (`check_posts.rb` / `TextFieldArtifacts`)

Add a check in `check_posts.rb` rejecting `\r` in post front matter strings
 while explicitly permitting `\n` (and `\n\n`) in `abstract` and `note`.

### 2. Theme rendering and citation exports (`mlresearch/jekyll-theme`)

Every consumer of `post.abstract` / `page.abstract` in `jekyll-theme` must
handle `"\n\n"` intentionally:

| File | Current behavior | Proposed behavior |
|---|---|---|
| `assets/bib/citeproc.yaml` | Updated on `fix-citeproc-yaml-quoting` to fold single `\n` → `' '` and preserve `\n\n` before `jsonify` | Keep; additionally collapse 3+ consecutive `\n` if any appear in hand-edited posts |
| `_includes/paper_abstract.html` | Outputs raw `{{ abstract }}` inside `<div id="abstract" class="abstract">`, so HTML collapses `\n\n` to a space | Split `abstract` on `"\n\n"` (after folding single `\n` → `' '`) and wrap each non-empty paragraph in `<p>…</p>` inside `<div id="abstract" class="abstract">` |
| `_includes/bibtex_entry` | `abstract = {{o}}{{ abstract }}{{c}}` | Keep: `\n\n` inside `{…}` is valid multi-paragraph BibTeX |
| `_includes/ris_entry` | `AB  - {{ abstract }}` | Fold all newlines to spaces (`replace: nl, " "` then squeeze) — blank lines terminate or corrupt line-tagged RIS records |
| `_includes/endnote_entry` | `%X {{ abstract }}` | Fold all newlines to spaces — blank lines terminate EndNote tagged records early |
| `_includes/paper_open_graph_meta.html` | `<meta property="og:description" content="{{ page.abstract \| truncate: 200 }}"/>` | Add `strip_newlines` before `truncate: 200` (matching `paper_twitter_meta.html`) |

**Why not `markdownify` in `paper_abstract.html`?** Kramdown parses underscores
and asterisks inside inline math (`$x_1 + x_2$`), turning `_1 + x_` into
`<em>1 + x</em>` and breaking MathJax rendering. Splitting on `"\n\n"` into
`<p>…</p>` elements renders multi-paragraph abstracts cleanly while leaving
LaTeX math untouched. Verify CSS spacing on `.abstract p` so single-paragraph
pages do not gain unwanted vertical margins (`p:first-child` / `p:last-child`).

### 3. Retrospective restoration across published volumes

Every volume repository (`v*`, `r*`) retains its submitted `.bib` file(s) in
Git history — either on `main`/`master` or in the intake commit reachable via
`git log --all --diff-filter=A -- '*.bib'` (the same provenance used for the
328-volume scan in [CIP-000C](cip000C.md)).

However, regenerating `_posts/*.md` wholesale from those `.bib` files would
overwrite post-publication corrections made directly on `gh-pages` (author
fixes, title/math fixes, retracted notes, and the CIP-000C fixes). We
therefore use a surgical, zero-clobber restoration tool
(`bin/restore_abstract_paragraphs.rb` or `pmfleet` subcommand):

1. **Locate source `.bib` per volume**: find the `.bib` blob(s) on
   `origin/main` / `origin/master` (preferring the latest `.bib` commit on the
   intake branch, falling back to `--diff-filter=A` when post-conversion
   cleanup removed `.bib` from the branch tip).
2. **Filter to affected entries only**: an entry is a candidate only if:
   - its source `.bib` `abstract` contains a paragraph break (`\r?\n[ \t]*\r?\n`
     or `\par`), **or**
   - its current `gh-pages` `_posts/*.md` `abstract` contains `\r`.
   Volumes with zero candidates are skipped completely.
3. **Compute reference outputs from source `.bib`**:
   - `legacy_flat`: output of the legacy `strip: true` pipeline (with `\r`
     stripped and `\r ` collapsed to `' '`).
   - `restored`: output of the new paragraph-preserving pipeline.
4. **Classify each candidate post against current `gh-pages`**:
   Let `current_clean = post['abstract'].gsub(/\r ?/, ' ').squeeze(' ')` (or
   exact `\r`-removed form `post['abstract'].gsub("\r", "")`).
   - **Case A — Unedited since intake (`post['abstract'].gsub("\r", "") == legacy_flat`)**:
     Replace only the `abstract` field in `_posts/<slug>.md` with `restored`,
     leaving every other front matter key and body byte intact.
   - **Case B — Stranded `\r` only, no paragraph breaks in `.bib`**:
     Remove `\r` cleanly (`\r ` → `' '`, lone `\r` → `' '`), preserving any
     unrelated post-publication edits.
   - **Case C — Post-publication edits present AND `.bib` had paragraph breaks**:
     Extract a context anchor around each `"\n\n"` boundary in `restored`
     (for example the trailing 25 characters of paragraph $i$ and leading 25
     characters of paragraph $i+1$). If every boundary matches uniquely in the
     current `gh-pages` abstract separated by whitespace, splice `"\n\n"` at
     each matched boundary so post-publication wording/math edits survive
     untouched.
   - **Case D — Ambiguous / heavily rewritten abstract**:
     Do not modify automatically; emit a structured review report listing the
     volume, post slug, and diff for manual inspection.
5. ** Dry-run first, then gated apply**:
   - Default mode `--dry-run` scans the fleet and writes a summary table
     (counts of Case A / B / C / D per volume) without touching working trees.
   - `--apply` modifies `gh-pages` checkouts, runs
     `pmlint posts --check --changed` on every modified volume, and commits
     with a clear reference to `CIP-000D`.

## Implementation Plan

1. **Phase 1 — Intake & unit tests (`papersite`)**:
   - Add `fold_paragraphs` / `fold_line_wraps` and CRLF normalization to
     `lib/mlresearch.rb` (and `lib/tidy_bibtex.rb`).
   - Add `\r` check to `lib/check_posts.rb`.
   - Add Ruby unit tests covering LF/CRLF wraps, `\n\n` blank lines, `\par`,
     brace-adjacent blank lines (`{math}.\n\nNext`), and non-prose field
     folding.
2. **Phase 2 — Theme updates (`mlresearch/jekyll-theme`)**:
   - Update `_includes/paper_abstract.html`, `_includes/ris_entry`,
     `_includes/endnote_entry`, `_includes/paper_open_graph_meta.html`, and
     check `.abstract p` CSS margins.
   - Extend `tests/python/test_citeproc_template.py` (or add a companion theme
     render test) to assert HTML `<p>…</p>` output, math underscore safety,
     and single-line RIS/EndNote output.
3. **Phase 3 — Retrospective dry-run survey**:
   - Implement the read-only fleet scanner over local/remote volume repos and
     record exact Case A / B / C / D counts across all ~353 volumes.
4. **Phase 4 — Retrospective apply & verification**:
   - Apply Case A / B / C updates across affected volumes, review any Case D
     entries by hand, verify with `pmlint posts --check --changed`, and spot-check
     live HTML and `citeproc.yaml` after Pages rebuilds.

## Backward Compatibility

- Single-paragraph LF abstracts (~99% of entries) produce identical YAML,
  `citeproc.yaml`, BibTeX, RIS, and EndNote output; in HTML they wrap inside
  `<div id="abstract" class="abstract"><p>…</p></div>` (CSS-checked so visual
  spacing matches).
- Multi-paragraph abstracts now contain `"\n\n"` in `_posts/*.md`,
  `citeproc.yaml` (as `\n\n` inside a JSON-quoted scalar), and BibTeX export,
  and render as distinct `<p>` paragraphs on paper pages.
- RIS, EndNote, and Open Graph descriptions remain single-line.

## Testing Strategy

- Ruby unit tests in `test/` for `mlresearch.rb` CRLF normalization,
  `fold_paragraphs` (`\n\n`, `\n   \n`, `\par`, CRLF blank lines, brace
  boundaries), and `check_posts.rb` `\r` detection.
- Offline Jekyll template tests in `tests/python/` verifying `citeproc.yaml`,
  `paper_abstract.html` (`<p>` paragraphs without mangling `$x_1 + x_2$`),
  `ris_entry`, and `endnote_entry`.
- Fleet dry-run report reviewed before any `gh-pages` commits, followed by
  `pmlint posts --check --changed` on every modified volume.

## Related Requirements

- Implements [REQ-0003](../requirements/req0003_bibtex-validation-prevents-pipeline-failures.md)
  and aligns with [REQ-0005](../requirements/req0005_post-yaml-edits-validated.md)
  for the post-publication `gh-pages` path.

## Implementation Status

- [x] Phase 1: Intake paragraph folding (`lib/mlresearch.rb` + `test/test_abstract_paragraphs.rb`; CRLF/`check_posts`/`tidy_posts` already in `7fe9429`)
- [x] Phase 2: `jekyll-theme` `paper_abstract.html`, `citeproc.yaml`, RIS/EndNote, and Open Graph updates merged to `master` (`bd6fc9c`, `8fb1fd3`; verified by `tests/python/test_citeproc_template.py`)
- [x] Phase 3: Retrospective fleet dry-run survey across volume Git histories (`lib/restore_abstract_paragraphs.rb` + `test/test_restore_abstract_paragraphs.rb`): 334 volumes scanned, 413 multi-paragraph `.bib` entries across 47 volumes
- [x] Phase 4: Retrospective fleet apply and live verification across all 47 affected volumes (`v349` pilot `8f89794` + 46 volumes = 386 multi-paragraph abstracts restored on `gh-pages`; 7 already HTML/paragraph formatted; 4 entries with raw `\begin{enumerate}`/`\begin{itemize}` skipped and recorded under [2026-12-25_v65-abstract-brace-stripping](../backlog/bugs/2026-12-25_v65-abstract-brace-stripping.md))

## References

- `lib/mlresearch.rb` (`bibtohash`, `detex_abstract`, `BibTeX.parse`)
- `bibtex-ruby` `lib/bibtex/lexer.rb:154` (`value[1].gsub!(/\n\s*/, ' ')`)
- `mlresearch/jekyll-theme`: `assets/bib/citeproc.yaml`,
  `_includes/paper_abstract.html`, `_includes/ris_entry`,
  `_includes/endnote_entry`
- Backlog: [2026-12-25_citeproc-yaml-unquoted-names](../backlog/bugs/2026-12-25_citeproc-yaml-unquoted-names.md),
  [2026-12-25_carriage-returns-in-abstracts](../backlog/bugs/2026-12-25_carriage-returns-in-abstracts.md),
  [2026-12-25_preserve-abstract-paragraphs](../backlog/features/2026-12-25_preserve-abstract-paragraphs.md)
