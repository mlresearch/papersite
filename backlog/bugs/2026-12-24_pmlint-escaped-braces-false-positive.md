---
id: "2026-12-24_pmlint-escaped-braces-false-positive"
title: "pmlint flags valid literal \\{ \\} braces in abstracts (false positive)"
status: "Completed"
priority: "Medium"
created: "2026-12-24"
last_updated: "2026-12-24"
category: "bugs"
related_cips: ["0008", "0009"]
owner: "Neil Lawrence"
dependencies: []
tags:
- backlog
- pmlint
- check-volume
- bibtex
- false-positive
---

# Task: pmlint flags valid literal `\{` `\}` braces in abstracts (false positive)

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

Found while reviewing the AutoML 2026 initial submission
([mlresearch/v358](https://github.com/mlresearch/v358)). `pmlint --check` failed
on the already-merged volume with:

```
[qin26a] line 89: \{ found — should be unescaped
[qin26a] line 89: \} found — should be unescaped
```

The abstract reads `... a total size of $650$k \{$architecture, accuracy$\} pairs.`
That is valid LaTeX: `\{` and `\}` are the standard way to write literal braces,
and `$\{x : x > 0\}$` is standard set notation in math.

The "Escaped characters" check
([CIP-0008](../../cip/cip0008.md) intake lint; shared with the post-publication
lint in [CIP-0009](../../cip/cip0009.md) via `lib/text_field_artifacts.rb`)
targets conversion artifacts such as `\\textit\{...\}` or `T^\{-1\}`, where a
whole field has been over-escaped. It was a plain substring match, so it could
not tell those from deliberate literal braces. The only existing exemption was
`\left\{` / `\right\}`.

## Acceptance Criteria

- [x] `\{` / `\}` are reported only when the same abstract/title also shows
      over-escaping: a brace-argument command followed by `\{`
      (`\\textit\{`, `\mathbb\{`), a sub/superscript followed by `\{`
      (`T^\{-1\}`, `D\_\{i\}`), or `\{` opening a group with a doubled command
      (`\{\\em ...\}`).
- [x] `\$` and `\_` continue to be reported unconditionally (unchanged).
- [x] Real over-escaping is still caught: the `v304_original` regression
      fixture still reports `should be unescaped` for the `\\textit\{`-style cases.
- [x] New fixture `tests/fixtures/literal_braces/` (v358-style
      `\{$architecture, accuracy$\}`, `$y \in \{0, 1\}$`, `$\{x : x > 0\}$`)
      passes with no `should be unescaped`, and fails on the previous code.
- [x] `tests/test_check_volume.sh` (88 passed, 0 failed),
      `tests/test_check_posts.sh` (42 passed, 0 failed) and
      `tests/test_tex_hyphenator.rb` pass.
- [x] `pmlint --check` on `v358` passes without editing the authors' abstract.

## Implementation Notes

- `lib/text_field_artifacts.rb`: new `BRACE_ARG_COMMANDS`,
  `ESCAPED_BRACE_ARTIFACT_RE` and `TextFieldArtifacts.brace_artifacts?`;
  `escaped_char_issues` skips `\{`/`\}` unless the field shows artifacts. This
  covers the published-volume path (`check_posts`) as well.
- `lib/check_volume.rb`: `check_escaped_chars` now collects each
  `abstract`/`title` field and decides per field before reporting, since the
  decision needs the whole field rather than one line. A field not closed with
  `},` no longer leaks into the next entry.
- Known limitation: the heuristic is deliberately conservative. A field that
  contains only an over-escaped brace with no command or script before it
  (for example a bare `\{x\}`) is no longer reported. That is indistinguishable
  from a literal brace, so we accept it rather than reject valid text.
- Rejected alternative: rewriting the authors' abstract to avoid braces. That
  edits author content to suit a tool and leaves the tool wrong for later volumes.

## Related

- CIP: [0008](../../cip/cip0008.md) (intake lint), [0009](../../cip/cip0009.md) (shared artifact checks)
- Volume: mlresearch/v358, PR #1 (initial submission), PR #2 (bib edits)
- Docs: README "Lint a volume" checks table ("Escaped characters")

## Progress Updates

### 2026-12-24

Task created and completed in the same session. Root cause identified as a
substring-match false positive in the escaped-character check; fixed in
`lib/text_field_artifacts.rb` and `lib/check_volume.rb`, with the
`literal_braces` fixture added. The code, fixture, this task and the README
table update landed together in one commit.
