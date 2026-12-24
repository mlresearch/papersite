#!/bin/bash
# =============================================================================
# scan_posts_fleet.sh — read-only fleet scan of published _posts
# =============================================================================
#
# For every local volume clone whose gh-pages ref has _posts/, exports
# _posts/ and _config.yml from that ref into a temporary directory and reports:
#   - posts lacking bibtex_author   (lib/fill_bibtex_author.rb, check mode)
#   - pmlint posts result            (lib/check_posts.rb)
#
# Working trees are never touched. Output is TSV on stdout (progress on stderr).
#
# Usage:
#   bin/scan_posts_fleet.sh [--fetch] [--ref REF] [--clones-dir DIR]
#                           [--details FILE] [VOL ...]
#
#   --fetch        git fetch origin gh-pages in each clone first (updates refs only)
#   --ref REF      ref to scan (default origin/gh-pages)
#   --clones-dir   directory of vNNN / rNNN clones (default ~/mlresearch)
#   --details FILE also write one row per pmlint posts issue to FILE
#   VOL ...        restrict to these volumes (e.g. v22 v101)
#
# Columns: volume posts missing_bibtex_author fill_status lint_status lint_errors
#   fill_status: ok | missing | unencodable
#   lint_status: pass | fail
# Details columns: volume post category message
#   category: wrap_hyphen | carriage_return | ligature | escape | mojibake |
#             name | other

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLONES_DIR="$HOME/mlresearch"
REF="origin/gh-pages"
FETCH=0
DETAILS=""
VOLS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --fetch) FETCH=1; shift ;;
    --ref) REF="$2"; shift 2 ;;
    --clones-dir) CLONES_DIR="$2"; shift 2 ;;
    --details) DETAILS="$2"; shift 2 ;;
    -h|--help) sed -n 2,29p "$0"; exit 0 ;;
    *) VOLS+=("$1"); shift ;;
  esac
done

if [[ ${#VOLS[@]} -eq 0 ]]; then
  for dir in "$CLONES_DIR"/v[0-9]*/ "$CLONES_DIR"/r[0-9]*/; do
    [[ -d "${dir}.git" ]] || continue
    VOLS+=("$(basename "$dir")")
  done
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

printf 'volume\tposts\tmissing_bibtex_author\tfill_status\tlint_status\tlint_errors\n'
[[ -n "$DETAILS" ]] && printf 'volume\tpost\tcategory\tmessage\n' >"$DETAILS"

# Summary "Issues:" lines look like "    - _posts/x.md: message".
issue_rows() {
  local vol="$1"
  sed 's/\x1b\[[0-9;]*m//g' | awk -v vol="$vol" '
    /^  Issues:/ { on = 1; next }
    on && /^    - / {
      line = substr($0, 7)
      post = ""; msg = line
      if (match(line, /^_posts\/[^:]*\.md: /)) {
        post = substr(line, 8, RLENGTH - 9); msg = substr(line, RLENGTH + 1)
      }
      if (msg ~ /PDF wrap hyphen/) cat = "wrap_hyphen"
      else if (msg ~ /U\+000D/) cat = "carriage_return"
      else if (msg ~ /ligature/) cat = "ligature"
      else if (msg ~ /mojibake|dotless i|Latin-1|U\+FFFD/) cat = "mojibake"
      else if (msg ~ /escaped|backslash|\\\\/) cat = "escape"
      else if (msg ~ /author|YAML given|name/) cat = "name"
      else cat = "other"
      gsub(/\t/, " ", msg)
      printf "%s\t%s\t%s\t%s\n", vol, post, cat, msg
    }'
}

for vol in "${VOLS[@]}"; do
  repo="$CLONES_DIR/$vol"
  [[ -d "$repo/.git" ]] || continue
  if [[ "$FETCH" -eq 1 ]]; then
    # Explicit refspec: single-branch clones do not update origin/gh-pages
    # from a bare "fetch origin gh-pages".
    git -C "$repo" fetch -q origin '+refs/heads/gh-pages:refs/remotes/origin/gh-pages' 2>/dev/null \
      || echo "$vol: fetch failed" >&2
  fi
  git -C "$repo" rev-parse -q --verify "$REF^{commit}" >/dev/null || continue
  git -C "$repo" cat-file -e "$REF:_posts" 2>/dev/null || continue

  echo "$vol" >&2
  out="$TMP/$vol"
  mkdir -p "$out"
  paths=(_posts)
  git -C "$repo" cat-file -e "$REF:_config.yml" 2>/dev/null && paths+=(_config.yml)
  git -C "$repo" archive "$REF" "${paths[@]}" | tar -x -C "$out"

  posts=$(find "$out/_posts" -name '*.md' | wc -l | tr -d ' ')

  fill_out=$(ruby "$ROOT/lib/fill_bibtex_author.rb" -d "$out" 2>&1)
  case $? in
    0) fill_status=ok; missing=0 ;;
    1) fill_status=missing
       missing=$(sed -n 's/^fill_bibtex_author: \([0-9][0-9]*\) post(s) lack.*/\1/p' <<<"$fill_out") ;;
    *) fill_status=unencodable; missing=$(grep -c '✗' <<<"$fill_out") ;;
  esac

  lint_out=$(ruby "$ROOT/lib/check_posts.rb" -d "$out" 2>&1)
  if [[ $? -eq 0 ]]; then
    lint_status=pass; lint_errors=0
  else
    lint_status=fail
    lint_errors=$(sed -n 's/.*✗ \([0-9][0-9]*\) issue(s).*/\1/p' <<<"$lint_out" | head -1)
    lint_errors=${lint_errors:-?}
    [[ -n "$DETAILS" ]] && issue_rows "$vol" <<<"$lint_out" >>"$DETAILS"
  fi

  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$vol" "$posts" "$missing" "$fill_status" "$lint_status" "$lint_errors"
  rm -rf "$out"
done
