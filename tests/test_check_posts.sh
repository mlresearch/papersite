#!/usr/bin/env bash
# =============================================================================
# test_check_posts.sh — Smoke tests for lib/check_posts.rb / pmlint posts
# =============================================================================
#
# Usage (from papersite root):
#   bash tests/test_check_posts.sh
#   bash tests/test_check_posts.sh --verbose
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PMLINT="$ROOT/bin/pmlint"
CHECK="$ROOT/lib/check_posts.rb"
FIXTURES="$SCRIPT_DIR/fixtures"
VERBOSE="${1:-}"
export PMLINT_SKIP_UPDATE=1
export PAPERSITE_ROOT="$ROOT"
# Captured output goes in a directory per run, so copies can run at once.
OUT_DIR="$(mktemp -d)"
trap 'rm -rf "$OUT_DIR"' EXIT

PASS=0
FAIL=0
ERRORS=()

assert_eq() {
  local name="$1" got="$2" want="$3"
  if [[ "$got" == "$want" ]]; then
    PASS=$((PASS + 1))
    if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: $name"; fi
  else
    FAIL=$((FAIL + 1))
    ERRORS+=("FAIL [$name]: got='$got' want='$want'")
    echo "  ✗ FAIL: $name (got='$got' want='$want')"
  fi
}

checksum_tree() {
  local dir="$1"
  (cd "$dir" && find . -type f | sort | while IFS= read -r f; do cksum "$f"; done)
}
echo "=== check_posts / pmlint posts smoke tests ==="

# --- clean fixture passes; tree untouched ---
TMP=$(mktemp -d)
cp -R "$FIXTURES/posts_clean" "$TMP/vol"
BEFORE=$(checksum_tree "$TMP/vol")
set +e
ruby "$CHECK" -d "$TMP/vol" >"$OUT_DIR/check_posts_clean.txt" 2>&1
rc=$?
set -e
assert_eq "check_posts clean exit" "$rc" "0"
AFTER=$(checksum_tree "$TMP/vol")
assert_eq "check_posts does not touch tree" "$BEFORE" "$AFTER"
rm -rf "$TMP"

# --- pmlint posts --check on clean ---
TMP=$(mktemp -d)
cp -R "$FIXTURES/posts_clean" "$TMP/v999"
set +e
(cd "$TMP/v999" && "$PMLINT" posts --check) >"$OUT_DIR/pmlint_posts_clean.txt" 2>&1
rc=$?
set -e
assert_eq "pmlint posts --check clean exit" "$rc" "0"
if grep -q "pmlint posts: PASSED" "$OUT_DIR/pmlint_posts_clean.txt"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: posts PASSED banner"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [missing posts PASSED banner]")
  echo "  ✗ FAIL: missing posts PASSED banner"
  if [[ -n "$VERBOSE" ]]; then cat "$OUT_DIR/pmlint_posts_clean.txt"; fi
fi
rm -rf "$TMP"

# --- grouping-brace check loads without latex-decode (published Unicode posts) ---
TMP=$(mktemp -d)
GEMTMP=$(mktemp -d)
cp -R "$FIXTURES/posts_abstract_grouping_ok" "$TMP/vol"
set +e
GEM_HOME="$GEMTMP" GEM_PATH="$GEMTMP" ruby "$CHECK" -d "$TMP/vol" >"$OUT_DIR/check_posts_nogems.txt" 2>&1
set -e
if grep -q "cannot load such file -- latex/decode" "$OUT_DIR/check_posts_nogems.txt"; then
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [check_posts required latex-decode for published abstracts]")
  echo "  ✗ FAIL: check_posts required latex-decode for published abstracts"
elif grep -q "abstract has no leftover grouping braces" "$OUT_DIR/check_posts_nogems.txt"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: check_posts grouping-ok without latex-decode"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [check_posts grouping-ok without latex-decode did not run]")
  echo "  ✗ FAIL: check_posts grouping-ok without latex-decode did not run"
  if [[ -n "$VERBOSE" ]]; then cat "$OUT_DIR/check_posts_nogems.txt"; fi
fi
rm -rf "$TMP" "$GEMTMP"

# --- soak-learned pass fixtures (LaTeX fold, placeholders, legacy URLs, mononym, special letters, currency \$, von particles) ---
for fix in posts_title_fold posts_software_placeholder posts_mononym_ok posts_special_letters posts_currency_dollars posts_von_particle posts_mojibake_ok posts_abstract_grouping_ok; do
  TMP=$(mktemp -d)
  cp -R "$FIXTURES/$fix" "$TMP/vol"
  set +e
  ruby "$CHECK" -d "$TMP/vol" >"$OUT_DIR/check_posts_pass.txt" 2>&1
  rc=$?
  set -e
  assert_eq "check_posts $fix exit" "$rc" "0"
  rm -rf "$TMP"
done

# --- inverted mononym warns but does not fail (warn-first policy) ---
TMP=$(mktemp -d)
cp -R "$FIXTURES/posts_mononym_inverted" "$TMP/vol"
set +e
ruby "$CHECK" -d "$TMP/vol" >"$OUT_DIR/check_posts_mononym_warn.txt" 2>&1
rc=$?
set -e
assert_eq "check_posts posts_mononym_inverted exit" "$rc" "0"
if grep -qi "mononym should use family" "$OUT_DIR/check_posts_mononym_warn.txt"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: inverted mononym warns"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [posts_mononym_inverted missing mononym warning]")
  echo "  ✗ FAIL: posts_mononym_inverted missing mononym warning"
  if [[ -n "$VERBOSE" ]]; then cat "$OUT_DIR/check_posts_mononym_warn.txt"; fi
fi
rm -rf "$TMP"

# --- failure classes ---
for pair in \
  "posts_bad_yaml:invalid YAML" \
  "posts_bad_extras:extras must be a list" \
  "posts_author_mismatch:author count" \
  "posts_author_swap:author / bibtex_author mismatch" \
  "posts_missing_pdf:missing required key: pdf" \
  "posts_control_char:non-printable" \
  "posts_title_mismatch:title and tex_title diverge" \
  "posts_wrap_hyphens:PDF wrap hyphen" \
  "posts_textbackslash:textbackslash" \
  "posts_sections_mismatch:does not match declared sections" \
  "posts_name_commands:unrecognised LaTeX control sequence" \
  "posts_name_commands:raw LaTeX in author" \
  "posts_mojibake:UTF-8 read as Latin-1" \
  "posts_mojibake:U+FFFD replacement character" \
  "posts_mojibake:author #1 family: dotless i with combining accent" \
  "posts_abstract_grouping_braces:leftover TeX grouping brace"
do
  fix="${pair%%:*}"
  needle="${pair#*:}"
  TMP=$(mktemp -d)
  cp -R "$FIXTURES/$fix" "$TMP/vol"
  set +e
  ruby "$CHECK" -d "$TMP/vol" >"$OUT_DIR/check_posts_bad.txt" 2>&1
  rc=$?
  set -e
  assert_eq "check_posts $fix exit" "$rc" "1"
  if grep -qi "$needle" "$OUT_DIR/check_posts_bad.txt"; then
    PASS=$((PASS + 1))
    if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: $fix reports $needle"; fi
  else
    FAIL=$((FAIL + 1))
    ERRORS+=("FAIL [$fix missing message: $needle]")
    echo "  ✗ FAIL: $fix missing message: $needle"
    if [[ -n "$VERBOSE" ]]; then cat "$OUT_DIR/check_posts_bad.txt"; fi
  fi
  rm -rf "$TMP"
done

# --- sectioned posts that match _config.yml pass ---
TMP=$(mktemp -d)
cp -R "$FIXTURES/posts_sections_ok" "$TMP/vol"
set +e
ruby "$CHECK" -d "$TMP/vol" >"$OUT_DIR/check_posts_sections_ok.txt" 2>&1
rc=$?
set -e
assert_eq "check_posts posts_sections_ok exit" "$rc" "0"
rm -rf "$TMP"

# --- failure summary repeats issues after the per-file ticks ---
TMP=$(mktemp -d)
cp -R "$FIXTURES/posts_control_char" "$TMP/vol"
set +e
ruby "$CHECK" -d "$TMP/vol" >"$OUT_DIR/check_posts_summary.txt" 2>&1
set -e
if grep -qi "non-printable" <<<"$(sed -n '/Issues:/,$p' "$OUT_DIR/check_posts_summary.txt")"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: summary Issues: lists non-printable"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [summary Issues: missing non-printable]")
  echo "  ✗ FAIL: summary Issues: missing non-printable"
  if [[ -n "$VERBOSE" ]]; then cat "$OUT_DIR/check_posts_summary.txt"; fi
fi
if grep -q "_posts/" <<<"$(sed -n '/Issues:/,$p' "$OUT_DIR/check_posts_summary.txt")"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: summary Issues: include post path"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [summary Issues: missing _posts/ path]")
  echo "  ✗ FAIL: summary Issues: missing _posts/ path"
fi
rm -rf "$TMP"

# --- pmlint posts --fix repairs wrap hyphens / textbackslash then passes ---
TMP=$(mktemp -d)
cp -R "$FIXTURES/posts_wrap_hyphens" "$TMP/v991"
set +e
(cd "$TMP/v991" && "$PMLINT" posts --check) >"$OUT_DIR/pmlint_posts_wrap_check.txt" 2>&1
rc=$?
set -e
assert_eq "pmlint posts --check wrap fixture fails" "$rc" "1"
set +e
(cd "$TMP/v991" && "$PMLINT" posts --fix) >"$OUT_DIR/pmlint_posts_wrap_fix.txt" 2>&1
rc=$?
set -e
assert_eq "pmlint posts --fix wrap fixture exits 0" "$rc" "0"
if grep -q 'pmlint posts: PASSED' "$OUT_DIR/pmlint_posts_wrap_fix.txt" \
  && grep -q 'tidy_posts' "$OUT_DIR/pmlint_posts_wrap_fix.txt"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: posts --fix wrap repaired"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [posts --fix wrap did not pass]")
  echo "  ✗ FAIL: posts --fix wrap did not pass"
  if [[ -n "$VERBOSE" ]]; then cat "$OUT_DIR/pmlint_posts_wrap_fix.txt"; fi
fi
if ! grep -qE '[A-Za-z]- [a-z]' "$TMP/v991/_posts/"*.md; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: wrap hyphens removed from post file"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [wrap hyphens still in post after --fix]")
  echo "  ✗ FAIL: wrap hyphens still in post after --fix"
fi
rm -rf "$TMP"

TMP=$(mktemp -d)
cp -R "$FIXTURES/posts_textbackslash" "$TMP/v992"
set +e
(cd "$TMP/v992" && "$PMLINT" posts --fix) >"$OUT_DIR/pmlint_posts_tbs_fix.txt" 2>&1
rc=$?
set -e
assert_eq "pmlint posts --fix textbackslash exits 0" "$rc" "0"
if ! grep -q 'textbackslash' "$TMP/v992/_posts/"*.md; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: textbackslash removed from post file"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [textbackslash still in post after --fix]")
  echo "  ✗ FAIL: textbackslash still in post after --fix"
fi
rm -rf "$TMP"

# --- \r escapes from a CRLF .bib: flagged, then removed by tidy_posts ---
TMP=$(mktemp -d)
cp -R "$FIXTURES/posts_carriage_return" "$TMP/v993"
CR_POST="$TMP/v993/_posts/2026-04-06-crlf26a.md"
set +e
ruby "$ROOT/lib/check_posts.rb" -d "$TMP/v993" >"$OUT_DIR/cr_before.txt" 2>&1
rc=$?
set -e
assert_eq "carriage return fails check before fix" "$rc" "1"
set +e
(cd "$TMP/v993" && "$PMLINT" posts --fix) >"$OUT_DIR/cr_fix.txt" 2>&1
rc=$?
set -e
assert_eq "pmlint posts --fix carriage return exits 0" "$rc" "0"
if grep -q '^title: "Carriage Return Fixture Paper"$' "$CR_POST" \
  && grep -qF '$\\rho$ for J{\\r{u}}rgen'"'"'s data. It works on the' "$CR_POST" \
  && grep -qF '  HiggsML Challenge and clinical data."' "$CR_POST"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: \\r escapes removed, TeX \\\\r kept"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [carriage return escapes not removed cleanly]")
  echo "  ✗ FAIL: carriage return escapes not removed cleanly"
  if [[ -n "$VERBOSE" ]]; then cat "$CR_POST"; fi
fi
# --only cr leaves other repairs (a wrap hyphen) for their own commit.
cp "$FIXTURES/posts_carriage_return/_posts/2026-04-06-crlf26a.md" "$CR_POST"
ruby -e 'p = ARGV[0]; t = File.read(p); t.sub!("It works on", "It is a projec- tion on"); File.write(p, t)' "$CR_POST"
ruby "$ROOT/lib/tidy_posts.rb" -d "$TMP/v993" --only cr --quiet
if ! grep -qF 'Return\r' "$CR_POST" && grep -qF 'projec- tion' "$CR_POST"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: --only cr removes CRs and keeps the wrap"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [--only cr did not isolate the CR repair]")
  echo "  ✗ FAIL: --only cr did not isolate the CR repair"
fi
# --only dotless composes "ı́" into "í" and leaves Latin-1 / U+FFFD text for
# corrections entries.
MOJI_TMP=$(mktemp -d)
cp -R "$FIXTURES/posts_mojibake" "$MOJI_TMP/v994"
MOJI_POST="$MOJI_TMP/v994/_posts/2026-04-06-moji26a.md"
ruby "$ROOT/lib/tidy_posts.rb" -d "$MOJI_TMP/v994" --only dotless --quiet
if grep -q '^- given: Jiří$' "$MOJI_POST" && grep -q '^  family: Martínek$' "$MOJI_POST" \
  && ! grep -q 'ı' "$MOJI_POST" && grep -q 'trackÂ' "$MOJI_POST"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: --only dotless composes accents, leaves Latin-1 text"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [--only dotless did not compose the accented names]")
  echo "  ✗ FAIL: --only dotless did not compose the accented names"
  if [[ -n "$VERBOSE" ]]; then cat "$MOJI_POST"; fi
fi
# A literal "\r " in a plain scalar is text, not a CR: tidy must refuse.
ruby -e 'p = ARGV[0]; t = File.read(p); t.sub!(/^abstract: .*$/, "abstract: Plain text with \\r inside."); File.write(p, t)' "$CR_POST"
BEFORE=$(cat "$CR_POST")
set +e
ruby "$ROOT/lib/tidy_posts.rb" -d "$TMP/v993" >"$OUT_DIR/cr_refuse.txt" 2>&1
rc=$?
set -e
assert_eq "tidy_posts refuses non-CR \\r" "$rc" "1"
assert_eq "tidy_posts leaves non-CR \\r file untouched" "$(cat "$CR_POST")" "$BEFORE"
rm -rf "$TMP"

# --- cross-line YAML wrap (ap-\n  proximations) fixed by tidy_posts ---
TMP=$(mktemp -d)
mkdir -p "$TMP/vol/_posts"
cp "$FIXTURES/posts_clean/_posts/2026-04-06-doe26a.md" "$TMP/vol/_posts/cross.md"
# Insert a cross-line wrap into the abstract
ruby -e '
path = ARGV[0]
t = File.read(path)
t.sub!(/abstract: This is a valid fixture post for pmlint posts checks\./,
       "abstract: This is a valid fixture post for pmlint posts checks with ap-\n  proximations remaining.")
File.write(path, t)
' "$TMP/vol/_posts/cross.md"
set +e
ruby "$ROOT/lib/check_posts.rb" -d "$TMP/vol" >"$OUT_DIR/cross_before.txt" 2>&1
rc=$?
set -e
assert_eq "cross-line wrap fails check before fix" "$rc" "1"
set +e
(cd "$TMP/vol" && "$PMLINT" posts --fix) >"$OUT_DIR/cross_fix.txt" 2>&1
rc=$?
set -e
assert_eq "pmlint posts --fix cross-line exits 0" "$rc" "0"
if grep -q 'approximations' "$TMP/vol/_posts/cross.md" && ! grep -qE 'ap-$' "$TMP/vol/_posts/cross.md"; then
  PASS=$((PASS + 1))
  if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: cross-line wrap joined"; fi
else
  FAIL=$((FAIL + 1))
  ERRORS+=("FAIL [cross-line wrap not joined]")
  echo "  ✗ FAIL: cross-line wrap not joined"
  if [[ -n "$VERBOSE" ]]; then cat "$TMP/vol/_posts/cross.md"; fi
fi
rm -rf "$TMP"

# --- intake still skips published (regression) ---
TMP=$(mktemp -d)
cp -R "$FIXTURES/clean_volume" "$TMP/v996"
(
  cd "$TMP/v996"
  # Pin initial branch: CI runners often still default git init to "master".
  git init -q -b main
  git config user.email "test@example.com"
  git config user.name "Test"
  git add -A
  git commit -qm "main content"
  git checkout -qb gh-pages
  echo "title: test" > _config.yml
  git add _config.yml
  git commit -qm "site"
  git checkout -q main
)
set +e
(cd "$TMP/v996" && "$PMLINT" --check) >"$OUT_DIR/pmlint_intake_skip.txt" 2>&1
rc=$?
set -e
assert_eq "intake still skips published" "$rc" "0"
rm -rf "$TMP"

# --- fleet scan --details categorises issues per post (read-only) ---
TMP=$(mktemp -d)
mkdir -p "$TMP/clones/v997/_posts"
cp "$FIXTURES/posts_wrap_hyphens/_posts/"*.md "$FIXTURES/posts_carriage_return/_posts/"*.md "$TMP/clones/v997/_posts/"
(
  cd "$TMP/clones/v997"
  git init -q -b gh-pages
  git config user.email "test@example.com"
  git config user.name "Test"
  git add _posts
  git commit -qm "site"
)
set +e
"$ROOT/bin/scan_posts_fleet.sh" --ref gh-pages --clones-dir "$TMP/clones" --details "$TMP/details.tsv" v997 \
  >"$TMP/scan.tsv" 2>/dev/null
set -e
assert_eq "scan reports v997 failing" "$(awk -F'\t' '$1=="v997"{print $5}' "$TMP/scan.tsv")" "fail"
assert_eq "details lists carriage returns for crlf26a" \
  "$(awk -F'\t' '$2=="2026-04-06-crlf26a.md" && $3=="carriage_return"' "$TMP/details.tsv" | wc -l | tr -d ' ')" "3"
assert_eq "details lists wrap hyphens for wrap26a" \
  "$(awk -F'\t' '$2=="2026-04-06-wrap26a.md" && $3=="wrap_hyphen"' "$TMP/details.tsv" | wc -l | tr -d ' ' | sed 's/^0$/none/')" \
  "$(awk -F'\t' '$2=="2026-04-06-wrap26a.md"' "$TMP/details.tsv" | wc -l | tr -d ' ')"
assert_eq "scan leaves clone clean" "$(git -C "$TMP/clones/v997" status --short)" ""
rm -rf "$TMP"

echo
echo "Passed: $PASS  Failed: $FAIL"
if [[ "$FAIL" -gt 0 ]]; then
  printf '%s\n' "${ERRORS[@]}"
  exit 1
fi
echo "All check_posts smoke tests passed."
exit 0
