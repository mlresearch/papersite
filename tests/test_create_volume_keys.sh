#!/bin/bash

# =============================================================================
# test_create_volume_keys.sh — create_volume.rb must not drop papers
# =============================================================================
#
# papersite#2: invalid citekeys were dropped silently during generation.
# create_volume.rb must refuse the input and name every bad key *before*
# unicode tidying (which would rewrite the identifiers).
#
# Malformed author fields used to be skipped with a warning and exit status 0.
# create_volume.rb must name every such entry and write no posts.
#
# Usage:
#   bash tests/test_create_volume_keys.sh
#   bash tests/test_create_volume_keys.sh --verbose

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CREATE="$SCRIPT_DIR/../lib/create_volume.rb"
FIXTURES="$SCRIPT_DIR/fixtures"
VERBOSE="${1:-}"

PASS=0
FAIL=0
ERRORS=()

# Match with a here-string, not `echo "$output" | grep -q`: grep -q exits at the
# first match, echo can then die of SIGPIPE, and pipefail reports "no match".
assert_error() {
  local test_name="$1" output="$2" pattern="$3"
  if grep -qF "$pattern" <<<"$output"; then
    PASS=$((PASS + 1))
    if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: $test_name"; fi
  else
    FAIL=$((FAIL + 1))
    ERRORS+=("FAIL [$test_name]: expected to find '${pattern}'")
    echo "  ✗ FAIL: $test_name"
    echo "         expected: $pattern"
  fi
}

assert_exit_fail() {
  local test_name="$1" status="$2"
  if [[ "$status" -ne 0 ]]; then
    PASS=$((PASS + 1))
    if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: $test_name (correctly exits non-zero)"; fi
  else
    FAIL=$((FAIL + 1))
    ERRORS+=("FAIL [$test_name]: expected non-zero exit but got 0")
    echo "  ✗ FAIL: $test_name (expected failure exit)"
  fi
}

assert_exit_pass_check() {
  local test_name="$1" status="$2"
  if [[ "$status" -eq 0 ]]; then
    PASS=$((PASS + 1))
    if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: $test_name"; fi
  else
    FAIL=$((FAIL + 1))
    ERRORS+=("FAIL [$test_name]: expected zero exit but got ${status}")
    echo "  ✗ FAIL: $test_name"
  fi
}

echo "============================================================"
echo "  create_volume.rb dropped-paper tests"
echo "============================================================"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo
echo "── v328 original — non-ASCII BibTeX keys"

set +e
OUT=$(cd "$TMP" && ruby "$CREATE" -v 328 -b "$FIXTURES/v328_original/CPAL26.bib" --skip-pdf-check --quiet 2>&1)
STATUS=$?
set -e

assert_exit_fail "v328 create_volume exits non-zero" "$STATUS"
assert_error "v328 names miñoza26" "$OUT" "Non-ASCII character in key: 'miñoza26'"
assert_error "v328 names schrödter26" "$OUT" "Non-ASCII character in key: 'schrödter26'"

if [[ -d "$TMP/_posts" ]]; then
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [v328 no posts]: create_volume wrote _posts despite invalid keys")
  echo "  ✗ FAIL: v328 must not write _posts"
else
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: v328 did not write _posts"; fi
fi

echo
echo "── clean_volume — ASCII keys pass the key check"

CLEAN_BIB="$FIXTURES/clean_volume/proceedings.bib"
KEYS_RB="$SCRIPT_DIR/../lib/bibtex_keys.rb"
set +e
ruby -e "
  require '$KEYS_RB'
  BibTeXKeys.assert_valid_keys!(File.read('$CLEAN_BIB', encoding: 'UTF-8'))
"
STATUS=$?
set -e
assert_exit_pass_check "clean_volume keys are ASCII" "$STATUS"

echo
echo "── author_commas — malformed author fields"

AUTHORS="$TMP/authors"
mkdir "$AUTHORS"
cp "$FIXTURES/author_commas/proceedings.bib" "$AUTHORS/"
set +e
OUT=$(cd "$AUTHORS" && ruby "$CREATE" -v 895 -b proceedings.bib --skip-pdf-check --quiet 2>&1)
STATUS=$?
set -e
assert_exit_fail "author_commas create_volume exits non-zero" "$STATUS"
assert_error "author_commas counts entries" "$OUT" "Missing or malformed author field in 2 of 4 entries"
assert_error "author_commas names perreault26" "$OUT" "'perreault26': Alternate Training Procedures"
assert_error "author_commas names galvan-lopez26" "$OUT" "'galvan-lopez26': Soft Symbol Grounding"
assert_exit_pass_check "author_commas wrote no posts" "$(ls "$AUTHORS/_posts" | wc -l)"

echo
echo "── author_commas — all papers generated once corrected"

sed -i.bak -e 's/Vincent, Labib/Vincent and Labib/' -e 's/Nijesh , Belle/Nijesh and Belle/' "$AUTHORS/proceedings.bib"
set +e
OUT=$(cd "$AUTHORS" && ruby "$CREATE" -v 895 -b proceedings.bib --skip-pdf-check --quiet 2>&1)
STATUS=$?
set -e
assert_exit_pass_check "corrected volume exits zero" "$STATUS"
assert_error "corrected volume writes every post" "posts: $(ls "$AUTHORS/_posts" | wc -l | tr -d ' ')" "posts: 4"

echo
echo "── unmapped_unicode — cleaned bib left from an earlier run"

STALE="$TMP/stale"
mkdir "$STALE"
cp "$FIXTURES/unmapped_unicode/proceedings.bib" "$STALE/"
# A valid ASCII bib, which would build if it were used.
cp "$AUTHORS/proceedings.bib" "$STALE/proceedings_clean.bib"
set +e
OUT=$(cd "$STALE" && ruby "$CREATE" -v 896 -b proceedings.bib --skip-pdf-check --quiet 2>&1)
STATUS=$?
set -e
assert_exit_fail "stale cleaned bib: exits non-zero" "$STATUS"
assert_error "stale cleaned bib: reports the failed conversion" "$OUT" "Could not convert proceedings.bib to ASCII"
assert_exit_pass_check "stale cleaned bib: nothing generated" "$(find "$STALE" -name '_posts' -o -name '_config.yml' | wc -l)"

echo
echo "============================================================"
echo "  Results: ${PASS} passed, ${FAIL} failed"
echo "============================================================"

if [[ ${#ERRORS[@]} -gt 0 ]]; then
  echo
  for e in "${ERRORS[@]}"; do
    echo "  $e"
  done
  echo
  exit 1
else
  echo
  echo "  All tests passed."
  echo
  exit 0
fi
