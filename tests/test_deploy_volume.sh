#!/bin/bash
# =============================================================================
# test_deploy_volume.sh — deploy plan, and permission forms never being pushed
# =============================================================================
# Runs bin/deploy_volume.sh against throwaway repositories with a local bare
# "origin". Nothing leaves the temporary directory.
#
# USAGE: bash tests/test_deploy_volume.sh [--verbose]

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERBOSE="${1:-}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com

PASS=0
FAIL=0

check() {
  local name="$1"; shift
  if "$@"; then
    PASS=$((PASS + 1)); if [[ -n "$VERBOSE" ]]; then echo "  ✓ PASS: $name"; fi
  else
    FAIL=$((FAIL + 1)); echo "  ✗ FAIL: $name"
  fi
}

# new_volume CASE — a generated volume in $TMP/CASE/v999, committed and pushed
new_volume() {
  VOL="$TMP/$1/v999"; ORIGIN="$TMP/$1/origin.git"; FORMS="$TMP/$1/v999permissions"
  mkdir -p "$VOL/_posts" "$VOL/assets/doe26a"
  git init -q --bare "$ORIGIN"
  cd "$VOL"
  git init -q; git symbolic-ref HEAD refs/heads/main
  git remote add origin "$ORIGIN"
  touch Gemfile _config.yml README.md index.html proceedings.bib
  echo post > _posts/2026-01-01-permission26a.md
  echo paper > assets/doe26a/doe26a.pdf
}

add_forms() {
  mkdir -p v999permissions
  echo signed-doe > "v999permissions/doe26aPermission.pdf"
  echo signed-lee > "v999permissions/lee 26a é.pdf"
  echo signed-roe > roe26aPermission.pdf
}

commit_push() { git add -A; git commit -q -m "Submission"; git push -q origin HEAD; }
deploy() { SKIP_CONFIRM=1 bash "$ROOT/bin/deploy_volume.sh" 999 > "$TMP/out.txt" 2>&1; }
pushed() { git -C "$ORIGIN" -c core.quotepath=off ls-tree -r --name-only "$1"; }
no_forms() { ! pushed "$1" | grep -v '^_posts/' | grep -qiE 'permission|consent|agreement|copyright'; }
has_file() { pushed "$1" | grep -qxF "$2"; }
no_branch() { ! git -C "$ORIGIN" show-ref -q --verify "refs/heads/$1"; }
deploy_ok() { deploy || { cat "$TMP/out.txt"; return 1; }; }
deploy_stops() { ! deploy; }

echo "── forms tracked and on disk"
new_volume on_disk; add_forms; commit_push
check "deploys" deploy_ok
check "no forms on gh-pages" no_forms gh-pages
check "no forms on main" no_forms main
check "site published" has_file gh-pages _posts/2026-01-01-permission26a.md
check "papers kept on main" has_file main assets/doe26a/doe26a.pdf
check "form kept outside the repo" grep -q signed-doe "$FORMS/doe26aPermission.pdf"
check "form with spaces and accents kept" grep -q signed-lee "$FORMS/lee 26a é.pdf"
check "root form kept" grep -q signed-roe "$FORMS/roe26aPermission.pdf"

echo "── folder moved away by hand but deletion not committed"
new_volume moved; add_forms; commit_push
mv v999permissions "$FORMS"; rm roe26aPermission.pdf
check "deploys" deploy_ok
check "no forms on gh-pages" no_forms gh-pages
check "no forms on main" no_forms main

echo "── forms on an existing gh-pages branch"
new_volume redeploy; add_forms; commit_push
git checkout -q -b gh-pages; echo older > v999permissions/doe26aPermission.pdf; commit_push
git checkout -q main
check "deploys" deploy_ok
check "no forms on gh-pages" no_forms gh-pages
check "both versions kept" test "$(cat "$FORMS"/*doe26aPermission.pdf | sort | tr '\n' ' ')" = "older signed-doe "

echo "── unrecognised file that looks like a form"
new_volume suspect; mkdir extra; echo x > extra/signed-agreement-doe.pdf; commit_push
check "stops" deploy_stops
check "names the file" grep -q "extra/signed-agreement-doe.pdf" "$TMP/out.txt"
check "gh-pages not pushed" no_branch gh-pages

echo "── no forms"
new_volume clean; commit_push
check "deploys" deploy_ok
check "no forms folder created" test ! -e "$FORMS"

run_flags() { SKIP_CONFIRM=1 bash "$ROOT/bin/deploy_volume.sh" "$@" > "$TMP/out.txt" 2>&1; }
flags_fail() { ! run_flags "$@"; }
says() { grep -qE -- "$1" "$TMP/out.txt"; }
state() { git for-each-ref; git -C "$ORIGIN" for-each-ref; git status --porcelain; git symbolic-ref HEAD; }

echo "── dry run and mode selection"
new_volume plan
mkdir assets/dang26a assets/Smith26a assets/3dvision26a
echo post > _posts/2026-01-01-doe26a.md
commit_push
echo untracked > new.txt
BEFORE="$(state)"
check "dry run exits 0" run_flags 999 --dry-run
check "changes nothing" test "$(state)" = "$BEFORE"
check "totals" says 'assets: 4$'
check "single mode under threshold" says 'mode: +single'
check "letter d counted" says '^  d +2 +1  \(differ\)$'
check "upper case folded" says '^  s +1 +0'
check "non-letter ids reported" says '^  other +1 +0'
check "flags before the volume number" run_flags --dry-run --batched 999
check "--batched selects batched" says 'mode: +batched \(requested\)'
run_flags 999 --dry-run --batch-threshold 3
check "over threshold selects batched" says 'mode: +batched \(over threshold 3\)'
run_flags 999 --dry-run --batch-threshold 4
check "at threshold stays single" says 'mode: +single'
run_flags 999 --dry-run --from-letter M
check "--from-letter reported" says 'resume: from letter m$'
check "real batched deploy refused" flags_fail 999 --batched
check "refusal changes nothing" test "$(state)" = "$BEFORE"
check "bad letter rejected" flags_fail 999 --dry-run --from-letter mm
check "missing letter rejected" flags_fail 999 --from-letter
check "bad threshold rejected" flags_fail 999 --dry-run --batch-threshold x
check "unknown flag rejected" flags_fail 999 --dryrun
check "missing volume rejected" flags_fail --dry-run
check "over threshold still deploys as single commits" run_flags 999 --batch-threshold 1
check "and warns" says 'Warning: this volume is over the batch threshold'
check "gh-pages pushed" has_file gh-pages _posts/2026-01-01-doe26a.md

echo
echo "  Results: ${PASS} passed, ${FAIL} failed"
[[ "$FAIL" -eq 0 ]]
