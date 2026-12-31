#!/bin/bash

# =============================================================================
# test_check_volume.sh — Regression tests for check_volume.rb
# =============================================================================
#
# Each test runs check_volume.rb against a fixture directory and asserts that
# specific error strings appear (or don't appear) in the output.
#
# Fixtures:
#   fixtures/v304_original/   — Real bib from v304 PR before fixes
#                               (author errors, double backslashes, escaped chars)
#   fixtures/v328_original/   — Real bib from v328 PR before fixes
#                               (non-ASCII BibTeX keys)
#   fixtures/v283_original/   — Real brindise25a entry from v283 before fixes
#                               (mojibake C1 controls U+0080/U+009D in title)
#   fixtures/v316_original/   — Real lucassen25 entry from v316 before fixes
#                               (raw U+0002 STX PDF line-break artifacts)
#   fixtures/pdf_ligatures/   — Synthetic: Unicode ﬁ/ﬂ/ﬃ from PDF extraction
#   fixtures/pdf_wrap_hyphens/— Synthetic: ASCII "knowl- edge" PDF line-wrap hyphens
#   fixtures/textbackslash/   — Synthetic: \textbackslash{}log over-escaping
#   fixtures/mojibake/        — Synthetic: Ã©, Â+NBSP, U+FFFD; Portuguese SÃO passes
#   fixtures/name_control_sequences/ — Synthetic: unbraced \lo / \ssens in author
#                               names (v358 Płoński); valid braced commands pass
#   fixtures/pdfs_in_subdir/  — Synthetic: PDFs in pdfs/ not root
#   fixtures/supps_in_subdir/ — Synthetic: supps in supplementary_material/
#   fixtures/proper_names_ok/ — Synthetic: braced Bayesian/Markov stems; passes
#   fixtures/sections_ok/     — Synthetic: sections= names match paper section=
#   fixtures/sections_mismatch/ — Synthetic: "Full paper" vs "Full Papers" (v350)
#   fixtures/sections_missing/  — Synthetic: sectioned volume, paper missing section=
#   fixtures/literal_braces/  — Synthetic: valid \{ \} literal braces; must pass
#   fixtures/clean_volume/    — Synthetic: all checks should pass
#                               (includes legitimate UTF-8 punctuation)
#   fixtures/author_commas/   — Two real v357 author fields with a comma in place
#                               of " and ", plus valid suffix / mononym forms
#   fixtures/unmapped_unicode/ — Synthetic: characters with no LaTeX mapping
#   fixtures/abstract_grouping_ok/ — Synthetic: accent commands convert without leftover braces
# Usage:
#   cd ~/mlresearch/papersite
#   bash tests/test_check_volume.sh
#   bash tests/test_check_volume.sh --verbose

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECKER="$SCRIPT_DIR/../lib/check_volume.rb"
FIXTURES="$SCRIPT_DIR/fixtures"
VERBOSE="${1:-}"

# =============================================================================
# Mini test framework
# =============================================================================

PASS=0
FAIL=0
ERRORS=()

run_checker() {
  local vol="$1" dir="$2"
  ruby "$CHECKER" -v "$vol" -d "$dir" 2>&1 || true
}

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

assert_no_error() {
  local test_name="$1" output="$2" pattern="$3"
  if grep -qF "$pattern" <<<"$output"; then
    FAIL=$((FAIL + 1))
    ERRORS+=("FAIL [$test_name]: did NOT expect to find '${pattern}'")
    echo "  ✗ FAIL: $test_name"
    echo "         unexpected: $pattern"
  else
    PASS=$((PASS + 1))
    if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: $test_name"; fi
  fi
}

assert_exit_fail() {
  local test_name="$1" dir="$2" vol="$3"
  if ruby "$CHECKER" -v "$vol" -d "$dir" > /dev/null 2>&1; then
    FAIL=$((FAIL + 1))
    ERRORS+=("FAIL [$test_name]: expected non-zero exit but got 0")
    echo "  ✗ FAIL: $test_name (expected failure exit)"
  else
    PASS=$((PASS + 1))
    if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: $test_name (correctly exits non-zero)"; fi
  fi
}

assert_exit_pass() {
  local test_name="$1" dir="$2" vol="$3"
  if ruby "$CHECKER" -v "$vol" -d "$dir" > /dev/null 2>&1; then
    PASS=$((PASS + 1))
    if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: $test_name (correctly exits zero)"; fi
  else
    FAIL=$((FAIL + 1))
    ERRORS+=("FAIL [$test_name]: expected zero exit but got non-zero")
    echo "  ✗ FAIL: $test_name (expected clean pass)"
  fi
}

section() { echo; echo "── $1"; }

# =============================================================================
# Test suite
# =============================================================================

echo "============================================================"
echo "  check_volume.rb regression tests"
echo "============================================================"

# ---------------------------------------------------------------------------
section "v304 original — author name errors"
# ---------------------------------------------------------------------------
OUT=$(run_checker 304 "$FIXTURES/v304_original")

assert_error  "v304 no-comma YanjunXu"   "$OUT" "No comma in name: 'YanjunXu'"
assert_error  "v304 no-comma yimingqiao" "$OUT" "No comma in name: 'yimingqiao'"
assert_error  "v304 no-comma Ziboxu"     "$OUT" "No comma in name: 'Ziboxu'"
assert_error  "v304 no-comma ZeRong"     "$OUT" "No comma in name: 'ZeRong'"
assert_error  "v304 lowercase hu"        "$OUT" "Lowercase surname: 'hu, Jianhua'"
assert_error  "v304 lowercase shen"      "$OUT" "Lowercase surname: 'shen, yelong'"
assert_exit_fail "v304 exits non-zero"   "$FIXTURES/v304_original" 304

# ---------------------------------------------------------------------------
section "v304 original — double backslashes"
# ---------------------------------------------------------------------------
assert_error "v304 double-backslash wu25"    "$OUT" "[wu25]"
assert_error "v304 double-backslash jiang25" "$OUT" "[jiang25]"
assert_error "v304 double-backslash li25"    "$OUT" "[li25]"

# ---------------------------------------------------------------------------
section "v304 original — escaped chars in abstracts/titles"
# ---------------------------------------------------------------------------
assert_error "v304 escaped-dollar jiang25"  "$OUT" "should be unescaped"
assert_error "v304 escaped-brace wu25"      "$OUT" "should be unescaped"

# ---------------------------------------------------------------------------
section "v304 original — proceedings entry"
# ---------------------------------------------------------------------------
assert_error  "v304 volume not in braces" "$OUT" "volume value not wrapped in braces"
assert_no_error "v304 published present"  "$OUT" "Missing required field: published"

# ---------------------------------------------------------------------------
section "missing published — optional at submission"
# ---------------------------------------------------------------------------
TMP_PUB=$(mktemp -d)
cp -R "$FIXTURES/clean_volume/." "$TMP_PUB/"
# Strip published line from proceedings.bib
sed -i.bak '/published/d' "$TMP_PUB/proceedings.bib"
rm -f "$TMP_PUB/proceedings.bib.bak"
OUT=$(run_checker 999 "$TMP_PUB")
assert_no_error "no-published: not a missing-field error" "$OUT" "Missing required field: published"
assert_error    "no-published: notes optional" "$OUT" "published not set"
assert_exit_pass "no-published exits zero" "$TMP_PUB" 999
rm -rf "$TMP_PUB"

# ---------------------------------------------------------------------------
section "empty published = {} — still an error"
# ---------------------------------------------------------------------------
TMP_EMPTY=$(mktemp -d)
cp -R "$FIXTURES/clean_volume/." "$TMP_EMPTY/"
sed -i.bak 's/published.*=.*/published = {},/' "$TMP_EMPTY/proceedings.bib"
rm -f "$TMP_EMPTY/proceedings.bib.bak"
OUT=$(run_checker 999 "$TMP_EMPTY")
assert_error "empty-published: bad format" "$OUT" "published field present but not in YYYY-MM-DD format"
assert_exit_fail "empty-published exits non-zero" "$TMP_EMPTY" 999
rm -rf "$TMP_EMPTY"

# ---------------------------------------------------------------------------
section "v328 original — non-ASCII BibTeX keys"
# ---------------------------------------------------------------------------
OUT=$(run_checker 328 "$FIXTURES/v328_original")

assert_error "v328 non-ASCII miñoza26"   "$OUT" "Non-ASCII character in key"
assert_error "v328 non-ASCII schrödter" "$OUT" "Non-ASCII character in key"
assert_exit_fail "v328 exits non-zero"  "$FIXTURES/v328_original" 328

# ---------------------------------------------------------------------------
section "pdfs_in_subdir — PDFs in wrong location"
# ---------------------------------------------------------------------------
OUT=$(run_checker 999 "$FIXTURES/pdfs_in_subdir")

assert_error    "pdfs-subdir: error for pdfs/"  "$OUT" "PDF(s) in subdirectory 'pdfs/'"
assert_no_error "pdfs-subdir: no false positives on supps" "$OUT" "supplementary_material"
assert_exit_fail "pdfs-subdir exits non-zero"   "$FIXTURES/pdfs_in_subdir" 999

# ---------------------------------------------------------------------------
section "supps_in_subdir — supplementary files in wrong location"
# ---------------------------------------------------------------------------
OUT=$(run_checker 999 "$FIXTURES/supps_in_subdir")

assert_error    "supps-subdir: error for supplementary_material/" "$OUT" "supplementary file(s) in subdirectory 'supplementary_material/'"
assert_no_error "supps-subdir: PDFs are fine"   "$OUT" "PDF(s) in subdirectory"
assert_exit_fail "supps-subdir exits non-zero"  "$FIXTURES/supps_in_subdir" 999

# ---------------------------------------------------------------------------
section "clean_volume — all checks should pass"
# ---------------------------------------------------------------------------
OUT=$(run_checker 999 "$FIXTURES/clean_volume")

assert_no_error "clean: no author errors"        "$OUT" "No comma in name"
assert_no_error "clean: no double backslash"     "$OUT" "] line "
assert_no_error "clean: no escaped chars"        "$OUT" "should be unescaped"
assert_no_error "clean: no double-braced pages"    "$OUT" "double braces"
assert_no_error "clean: no missing PDF"          "$OUT" "Missing PDF for key"
assert_no_error "clean: no PDF subdir error"     "$OUT" "in subdirectory"
assert_no_error "clean: no non-ASCII key"        "$OUT" "Non-ASCII character in key"
assert_no_error "clean: no non-printable chars"  "$OUT" "non-printable character U+"
assert_no_error "clean: no PDF ligatures"        "$OUT" "PDF ligature"
assert_no_error "clean: no PDF wrap hyphens"     "$OUT" "PDF wrap hyphen"
assert_no_error "clean: no textbackslash"        "$OUT" "\\textbackslash found"
assert_exit_pass "clean exits zero"              "$FIXTURES/clean_volume" 999

# ---------------------------------------------------------------------------
section "pdf_ligatures — presentation-form ligatures from PDF extraction"
# ---------------------------------------------------------------------------
OUT=$(run_checker 888 "$FIXTURES/pdf_ligatures")

assert_error "pdf-ligatures: ffi (U+FB03)" "$OUT" "PDF ligature ﬃ (U+FB03)"
assert_error "pdf-ligatures: fi (U+FB01)"  "$OUT" "PDF ligature ﬁ (U+FB01)"
assert_error "pdf-ligatures: fl (U+FB02)"  "$OUT" "PDF ligature ﬂ (U+FB02)"
assert_error "pdf-ligatures: attributes to adams10a" "$OUT" "[adams10a]"
assert_no_error "pdf-ligatures: clean abstract not flagged" "$OUT" "[agovic10a]"
assert_exit_fail "pdf-ligatures exits non-zero" "$FIXTURES/pdf_ligatures" 888

# ---------------------------------------------------------------------------
section "pdf_wrap_hyphens — ASCII letter- space lowercase from PDF extraction"
# ---------------------------------------------------------------------------
OUT=$(run_checker 889 "$FIXTURES/pdf_wrap_hyphens")

assert_error "wrap-hyphens: knowl- edge" "$OUT" 'knowl- edge'
assert_error "wrap-hyphens: opti- mal"   "$OUT" 'opti- mal'
assert_error "wrap-hyphens: state- of-the-art" "$OUT" 'state- of-the-art'
assert_error "wrap-hyphens: attributes to adams10a" "$OUT" "[adams10a]"
assert_no_error "wrap-hyphens: clean abstract not flagged" "$OUT" "[agovic10a]"
assert_no_error "wrap-hyphens: en-dash abstract not flagged" "$OUT" "[brown10a]"
assert_exit_fail "wrap-hyphens exits non-zero" "$FIXTURES/pdf_wrap_hyphens" 889

# ---------------------------------------------------------------------------
section "textbackslash — over-escaped \\textbackslash{} in abstracts"
# ---------------------------------------------------------------------------
OUT=$(run_checker 890 "$FIXTURES/textbackslash")

assert_error "textbackslash: flags over-escape" "$OUT" '\textbackslash found'
assert_error "textbackslash: attributes to adams10a" "$OUT" "[adams10a]"
assert_no_error "textbackslash: clean abstract not flagged" "$OUT" "[agovic10a]"
assert_exit_fail "textbackslash exits non-zero" "$FIXTURES/textbackslash" 890

# ---------------------------------------------------------------------------
section "mojibake — UTF-8 read as Latin-1 and U+FFFD in abstracts"
# ---------------------------------------------------------------------------
OUT=$(run_checker 891 "$FIXTURES/mojibake")

assert_error "mojibake: flags Ã©" "$OUT" 'UTF-8 read as Latin-1 "Ã©" — probably "é"'
assert_error "mojibake: flags Â + no-break space" "$OUT" 'probably U+00A0'
assert_error "mojibake: flags U+FFFD" "$OUT" 'U+FFFD replacement character'
assert_error "mojibake: attributes to adams10a" "$OUT" "[adams10a]"
# Only the mojibake messages: Ã and Â themselves have no LaTeX mapping yet, which
# the unmapped-character check reports.
assert_no_error "mojibake: Portuguese SÃO / ÂNGELO not flagged" "$(echo "$OUT" | grep 'Latin-1 "')" "[agovic10a]"
assert_exit_fail "mojibake exits non-zero" "$FIXTURES/mojibake" 891

# ---------------------------------------------------------------------------
section "v283 original — mojibake C1 controls in title (U+0080/U+009D)"
# ---------------------------------------------------------------------------
OUT=$(run_checker 283 "$FIXTURES/v283_original")

assert_error "v283 non-printable U+0080" "$OUT" "non-printable character U+0080"
assert_error "v283 non-printable U+009D" "$OUT" "non-printable character U+009D"
assert_error "v283 attributes to brindise25a" "$OUT" "[brindise25a]"
assert_exit_fail "v283 exits non-zero" "$FIXTURES/v283_original" 283

# ---------------------------------------------------------------------------
section "v316 original — raw U+0002 STX PDF line-break artifacts"
# ---------------------------------------------------------------------------
OUT=$(run_checker 316 "$FIXTURES/v316_original")

assert_error "v316 non-printable U+0002" "$OUT" "non-printable character U+0002"
assert_error "v316 attributes to lucassen25" "$OUT" "[lucassen25]"
assert_exit_fail "v316 exits non-zero" "$FIXTURES/v316_original" 316

# ---------------------------------------------------------------------------
section "math_braces — \\left\\{ and \\right\\} must not be flagged as escaped braces"
# ---------------------------------------------------------------------------
OUT=$(run_checker 888 "$FIXTURES/math_braces")

# \left\{ and \right\} are valid LaTeX math — must NOT trigger the escaped-brace check
assert_no_error "math-braces: \\left\\{ not flagged" "$OUT" "should be unescaped"
# Volume should pass cleanly
assert_exit_pass "math-braces exits zero"            "$FIXTURES/math_braces" 888

# v304 still catches genuine \emph\{...\} mistakes (regression guard)
OUT=$(run_checker 304 "$FIXTURES/v304_original")
assert_error "escaped-brace still caught after left/right fix" "$OUT" "should be unescaped"

# ---------------------------------------------------------------------------
section "literal_braces — valid \\{ \\} literal braces must not be flagged"
# ---------------------------------------------------------------------------
OUT=$(run_checker 889 "$FIXTURES/literal_braces")

# \{$architecture, accuracy$\}, $y \in \{0, 1\}$ and $\{x : x > 0\}$ are valid LaTeX;
# only over-escaped conversion artifacts (\\textit\{...\}, ^\{-1\}) are errors.
assert_no_error "literal-braces: not flagged"   "$OUT" "should be unescaped"
assert_exit_pass "literal-braces exits zero"    "$FIXTURES/literal_braces" 889

# ---------------------------------------------------------------------------
section "abstract_grouping_ok — accent commands convert without leftover braces"
# ---------------------------------------------------------------------------
OUT=$(run_checker 999 "$FIXTURES/abstract_grouping_ok")
assert_no_error "grouping-ok: no leftover braces" "$OUT" "leftover TeX grouping"
assert_exit_pass "grouping-ok exits zero" "$FIXTURES/abstract_grouping_ok" 999

# ---------------------------------------------------------------------------
section "double_braced_pages — pages = {{4-24}} must be flagged"
# ---------------------------------------------------------------------------
OUT=$(run_checker 888 "$FIXTURES/double_braced_pages")

assert_error "double-braced pages: jones26a" "$OUT" "[jones26a]"
assert_error "double-braced pages: smith26a" "$OUT" "[smith26a]"
assert_exit_fail "double-braced pages exits non-zero" "$FIXTURES/double_braced_pages" 888

# ---------------------------------------------------------------------------
section "proper_names_unprotected — CIP-000B bracing errors + unknown acronym warn"
# ---------------------------------------------------------------------------
OUT=$(run_checker 99002 "$FIXTURES/proper_names_unprotected")

assert_error "proper-names: unprotected Bayesian" "$OUT" 'unprotected "Bayesian"'
assert_error "proper-names: unprotected Markov"   "$OUT" 'unprotected "Markov"'
assert_error "proper-names: mentions FOOBAR warn"  "$OUT" 'unknown acronym "FOOBAR"'
assert_exit_fail "proper-names unprotected exits non-zero" "$FIXTURES/proper_names_unprotected" 99002

# ---------------------------------------------------------------------------
section "proper_names_ok — braced stems pass"
# ---------------------------------------------------------------------------
OUT=$(run_checker 99003 "$FIXTURES/proper_names_ok")

assert_no_error "proper-names-ok: no unprotected Bayesian" "$OUT" 'unprotected "Bayesian"'
assert_no_error "proper-names-ok: no unprotected Markov"   "$OUT" 'unprotected "Markov"'
assert_no_error "proper-names-ok: no unknown FOOBAR"       "$OUT" 'unknown acronym "FOOBAR"'
assert_exit_pass "proper-names-ok exits zero"              "$FIXTURES/proper_names_ok" 99003

# ---------------------------------------------------------------------------
section "sections_ok — declared section names match paper section fields"
# ---------------------------------------------------------------------------
OUT=$(run_checker 991 "$FIXTURES/sections_ok")

assert_no_error "sections-ok: no mismatch" "$OUT" "does not match declared sections"
assert_no_error "sections-ok: no empty Full Papers" "$OUT" 'Declared section "Full Papers" has no papers'
assert_exit_pass "sections-ok exits zero" "$FIXTURES/sections_ok" 991

# ---------------------------------------------------------------------------
section "name_control_sequences — unbraced special-character commands in names"
# ---------------------------------------------------------------------------
OUT=$(run_checker 894 "$FIXTURES/name_control_sequences")

assert_error "name-cs: flags \\lo in plonska26a" "$OUT" "[plonska26a] author: unrecognised LaTeX control sequence '\\lo'"
assert_error "name-cs: suggests {\\l}o" "$OUT" "{\\l}o"
assert_error "name-cs: flags \\ssens in paessens26a" "$OUT" "[paessens26a] author: unrecognised LaTeX control sequence '\\ssens'"
assert_error "name-cs: suggests {\\ss}ens" "$OUT" "{\\ss}ens"
assert_no_error "name-cs: abstract text not flagged" "$OUT" "[plonska26a] abstract"
assert_no_error "name-cs: valid braced/accent commands pass" "$OUT" "[good26a] author: unrecognised"
assert_no_error "name-cs: proceedings editor not flagged" "$OUT" "[NameControlSequences2026]"
assert_exit_fail "name-cs exits non-zero" "$FIXTURES/name_control_sequences" 894

# ---------------------------------------------------------------------------
section "sections_mismatch — v350-style Full paper vs Full Papers"
# ---------------------------------------------------------------------------
OUT=$(run_checker 992 "$FIXTURES/sections_mismatch")

assert_error "sections-mismatch: Full paper vs Full Papers" "$OUT" "section = {Full paper} does not match declared sections"
assert_error "sections-mismatch: empty Full Papers" "$OUT" 'Declared section "Full Papers" has no papers'
assert_exit_fail "sections-mismatch exits non-zero" "$FIXTURES/sections_mismatch" 992

# ---------------------------------------------------------------------------
section "sections_missing — paper without section when volume is sectioned"
# ---------------------------------------------------------------------------
OUT=$(run_checker 993 "$FIXTURES/sections_missing")

assert_error "sections-missing: doe26a missing section" "$OUT" "[doe26a] missing section"
assert_exit_fail "sections-missing exits non-zero" "$FIXTURES/sections_missing" 993

# ---------------------------------------------------------------------------
section "permission forms — reported as a warning"
# ---------------------------------------------------------------------------
FORMS_VOL="$(mktemp -d)"
trap 'rm -rf "$FORMS_VOL"' EXIT
cp -R "$FIXTURES/clean_volume/." "$FORMS_VOL/"
OUT=$(run_checker 999 "$FORMS_VOL")
assert_error "permission-forms: none in clean volume" "$OUT" "No permission forms"

mkdir "$FORMS_VOL/v999permissions" "$FORMS_VOL/copyright"
touch "$FORMS_VOL/v999permissions/doe26aPermission.pdf" "$FORMS_VOL/copyright/smith26a.pdf"
OUT=$(run_checker 999 "$FORMS_VOL")
assert_error "permission-forms: counts and locates forms" "$OUT" "2 permission form file(s) in copyright/, v999permissions/"
assert_no_error "permission-forms: not treated as stranded papers" "$OUT" "move to root"
assert_exit_pass "permission-forms: warning does not fail the check" "$FORMS_VOL" 999

# ---------------------------------------------------------------------------
section "file sizes — over 20MB: warning before 2027, then an error"
# ---------------------------------------------------------------------------
SIZE_VOL="$(mktemp -d)"
trap 'rm -rf "$FORMS_VOL" "$SIZE_VOL"' EXIT
cp -R "$FIXTURES/clean_volume/." "$SIZE_VOL/"
# Sparse files: the size is set without writing the data.
make_sized() { ruby -e 'File.open(ARGV[0], "wb") { |f| f.truncate(ARGV[1].to_i) }' "$1" "$2"; }

make_sized "$SIZE_VOL/limit26a-supp.pdf" $((20 * 1024 * 1024))
OUT=$(run_checker 999 "$SIZE_VOL")
assert_error "file-sizes: exactly 20MB is allowed" "$OUT" "No paper or supplementary file is over 20MB"

make_sized "$SIZE_VOL/over26a-supp.pdf" $((20 * 1024 * 1024 + 1))
make_sized "$SIZE_VOL/large26a.pdf" $((30 * 1024 * 1024))
make_sized "$SIZE_VOL/large26a-supp.zip" $((25 * 1024 * 1024))
make_sized "$SIZE_VOL/notes.txt" $((40 * 1024 * 1024))
OUT=$(run_checker 999 "$SIZE_VOL")
assert_error "file-sizes: counts papers and supplementary files" "$OUT" "3 file(s) over the 20MB limit"
assert_error "file-sizes: names the paper and its size" "$OUT" "large26a.pdf (30.0MB)"
assert_error "file-sizes: includes zipped supplementary files" "$OUT" "large26a-supp.zip (25.0MB)"
assert_error "file-sizes: just over the limit is rounded up" "$OUT" "over26a-supp.pdf (20.1MB)"
assert_no_error "file-sizes: other files are ignored" "$OUT" "notes.txt"
assert_exit_pass "file-sizes: warning does not fail the check" "$SIZE_VOL" 999

set_published() { ruby -e 'f, d = ARGV; s = File.read(f); File.write(f, s.sub(/(\bpublished\s*=\s*)\{[^}]*\}/) { "#{$1}{#{d}}" })' "$SIZE_VOL"/*.bib "$1"; }
set_published 2026-12-31
assert_exit_pass "file-sizes: published 2026-12-31 gets a warning" "$SIZE_VOL" 999
set_published 2027-01-01
OUT=$(run_checker 999 "$SIZE_VOL")
assert_error "file-sizes: error lists the files" "$OUT" "large26a.pdf (30.0MB)"
assert_exit_fail "file-sizes: published 2027-01-01 gets an error" "$SIZE_VOL" 999

# Without published, today's date decides. Fake it, so the result is the same
# whenever the tests are run.
ruby -e 'f = ARGV[0]; File.write(f, File.read(f).sub(/^\s*published\s*=.*\n/, ""))' "$SIZE_VOL"/*.bib
TODAY_STUB="$FORMS_VOL/fake_today.rb"
cat > "$TODAY_STUB" <<'RUBY'
require 'date'
def Date.today; Date.iso8601(ENV.fetch('FAKE_TODAY')); end
RUBY
export RUBYOPT="-r$TODAY_STUB"
export FAKE_TODAY=2026-12-31
assert_exit_pass "file-sizes: no published date, checked 2026-12-31, gets a warning" "$SIZE_VOL" 999
FAKE_TODAY=2027-01-01
assert_exit_fail "file-sizes: no published date, checked 2027-01-01, gets an error" "$SIZE_VOL" 999
unset RUBYOPT FAKE_TODAY
rm "$SIZE_VOL"/over26a-supp.pdf "$SIZE_VOL"/large26a*
assert_exit_pass "file-sizes: files within the limit pass from 2027" "$SIZE_VOL" 999

# ---------------------------------------------------------------------------
section "author_commas — comma in place of ' and '"
# ---------------------------------------------------------------------------
OUT=$(run_checker 895 "$FIXTURES/author_commas")

assert_error "author-commas: v357 perreault26" "$OUT" "[perreault26] 3 commas in one name: 'Perreault, Vincent, Labib, Richard'"
assert_error "author-commas: space before comma" "$OUT" "[galvan-lopez26] 3 commas in one name: 'Upreti, Nijesh , Belle, Vaishak'"
assert_error "author-commas: two commas without a suffix" "$OUT" "[twocommas26] 2 commas in one name: 'Hertz, Alain, Labib'"
assert_no_error "author-commas: suffix, mononym and braced group pass" "$OUT" "[valid26]"
assert_exit_fail "author-commas exits non-zero" "$FIXTURES/author_commas" 895

# ---------------------------------------------------------------------------
section "unmapped_unicode — every character the build would refuse"
# ---------------------------------------------------------------------------
OUT=$(run_checker 896 "$FIXTURES/unmapped_unicode")

assert_error "unmapped: first character with its entry" "$OUT" "'ꙮ' (U+A66E"
assert_error "unmapped: location" "$OUT" "[smith26a] line 19"
assert_error "unmapped: second character in the same run" "$OUT" "'𐎀' (U+10380"
assert_error "unmapped: combining accent" "$OUT" "(U+0301"
assert_error "unmapped: combining circle" "$OUT" "(U+20DD"
assert_error "unmapped: combining mark advice" "$OUT" "is a combining mark, which cannot be converted reliably"
assert_no_error "unmapped: mapped characters pass" "$OUT" "'é' (U+00E9"
assert_exit_fail "unmapped exits non-zero" "$FIXTURES/unmapped_unicode" 896
OUT=$(run_checker 999 "$FIXTURES/clean_volume")
assert_no_error "unmapped: clean volume" "$OUT" "has no entry in unicode_replacements.yml"

# ---------------------------------------------------------------------------
section "PDF header volume and page count — reported as warnings"
# ---------------------------------------------------------------------------
PDF_VOL="$(mktemp -d)"
trap 'rm -rf "$FORMS_VOL" "$PDF_VOL"' EXIT
cp "$FIXTURES/clean_volume/proceedings.bib" "$PDF_VOL/"
MAKE_PDF="$SCRIPT_DIR/make_pdf.rb"

# The check must be skipped, not fail, when no extractor is installed.
ruby "$MAKE_PDF" "$PDF_VOL/smith26a.pdf" 10 "Proceedings of Machine Learning Research vol 284:1-10, 2026"
ruby "$MAKE_PDF" "$PDF_VOL/doe26a.pdf" 10 "Proceedings of Machine Learning Research vol 999:11-20, 2026"
RUBY_BIN="$(ruby -e 'print RbConfig.ruby')"
OUT=$(PATH=/nonexistent "$RUBY_BIN" "$CHECKER" -v 999 -d "$PDF_VOL" 2>&1 || true)
assert_error "pdf: skipped with a warning without an extractor" "$OUT" "Skipped: needs pdftotext and pdfinfo (Poppler) or gs (Ghostscript)"
assert_error "pdf: other checks still run without an extractor" "$OUT" "is ready for publication"

if ! { command -v pdftotext && command -v pdfinfo || command -v gs; } >/dev/null; then
  echo "  SKIPPED: the remaining PDF tests need Poppler or Ghostscript"
else
  OUT=$(run_checker 999 "$PDF_VOL")
  assert_error "pdf: names the wrong volume" "$OUT" "1 of 2 PDF(s) name volume 284 in the PMLR header, not 999: smith26a"
  assert_no_error "pdf: correct page counts pass" "$OUT" "page(s) but pages"
  assert_exit_pass "pdf: warning does not fail the check" "$PDF_VOL" 999

  # v357: corrected header stamped over the original, which stays in the text.
  ruby "$MAKE_PDF" "$PDF_VOL/smith26a.pdf" 9 "Proceedings of Machine Learning Research vol 284:1-9, 2026" \
    "Proceedings of Machine Learning Research vol 999:1-9, 2026"
  OUT=$(run_checker 999 "$PDF_VOL")
  assert_no_error "pdf: corrected header is not a warning" "$OUT" "in the PMLR header, not"
  assert_error "pdf: hidden header is mentioned" "$OUT" "1 PDF(s) name volume 999 but have another volume's header"
  assert_error "pdf: page count mismatch" "$OUT" "[smith26a] PDF has 9 page(s) but pages = {1--10} is 10"

  ruby "$MAKE_PDF" "$PDF_VOL/smith26a.pdf" 10 "Proceedings of Machine Learning Research vol 999:1-10, 2026"
  OUT=$(run_checker 999 "$PDF_VOL")
  assert_error "pdf: matching PDFs pass" "$OUT" "Header volumes and page counts agree with the bib"

  echo "not a PDF" > "$PDF_VOL/smith26a.pdf"
  OUT=$(run_checker 999 "$PDF_VOL")
  assert_error "pdf: unreadable PDF is reported" "$OUT" "Could not read 1 PDF(s): smith26a"
fi

# =============================================================================
# Summary
# =============================================================================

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
