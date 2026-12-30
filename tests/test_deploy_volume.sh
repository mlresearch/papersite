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
# Capture the listing first: with `pushed | grep -q`, a match can kill the writer
# with SIGPIPE, and pipefail would then make no_forms pass when a form is there.
no_forms() {
  local files
  files="$(pushed "$1")" || return 1
  files="$(grep -v '^_posts/' <<<"$files" || true)"
  ! grep -qiE 'permission|consent|agreement|copyright' <<<"$files"
}
has_file() {
  local files
  files="$(pushed "$1")" || return 1
  grep -qxF "$2" <<<"$files"
}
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
not() { ! "$@"; }
says_not() { ! says "$@"; }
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
check "bad letter rejected" flags_fail 999 --dry-run --from-letter mm
check "missing letter rejected" flags_fail 999 --from-letter
check "bad threshold rejected" flags_fail 999 --dry-run --batch-threshold x
check "unknown flag rejected" flags_fail 999 --dryrun
check "missing volume rejected" flags_fail --dry-run
check "still nothing changed" test "$(state)" = "$BEFORE"

echo "── untracked form inside assets"
new_volume in_assets; commit_push
echo signed > assets/doe26a/doe26aPermission.pdf
check "deploys" deploy_ok
check "no forms on main" no_forms main
check "form kept outside the repo" grep -q signed "$FORMS/doe26aPermission.pdf"

# generated_volume CASE — as create_volume.rb leaves it: PDFs moved from the
# root with git mv, everything else generated and not committed
generated_volume() {
  new_volume "$1"
  rm -r assets _posts Gemfile _config.yml index.html
  mkdir -p .github/workflows v999permissions
  echo template > README.md; echo intake > .github/workflows/pmlint.yml
  echo signed > v999permissions/adams26aPermission.pdf
  for id in adams26a baker26a brown26a Moore26a 3dvision26a; do echo "$id" > "$id.pdf"; done
  echo supp > baker26a-supp.zip
  commit_push
  mkdir _posts
  for id in adams26a baker26a brown26a Moore26a 3dvision26a; do
    mkdir -p "assets/$id"; git mv "$id.pdf" "assets/$id/$id.pdf"; echo "post $id" > "_posts/2026-01-01-$id.md"
  done
  git mv baker26a-supp.zip assets/baker26a/baker26a-supp.zip
  echo "# PMLR 999" > README.md
  for f in Gemfile _config.yml index.html proceedings_cleaned.bib; do echo "$f" > "$f"; done
}
# Contents of a pushed branch. The single-commit path leaves the intake workflow
# on gh-pages, where it only skips; batched deployment does not copy it there.
tree() { git -C "$ORIGIN" ls-tree -r "$1" | grep -v '\.github/workflows/pmlint\.yml$'; }
subjects() { git -C "$ORIGIN" log --format=%s "$1"; }
once() { [ "$(subjects "$1" | grep -cxF "$2")" = 1 ]; }
ever_on_main() { git -C "$ORIGIN" log --format= --name-only main | grep -c "$1" > /dev/null; }
clean() { [ -z "$(git status --porcelain)" ] && [ "$(git worktree list | wc -l | tr -d ' ')" = 1 ]; }
batched_ok() { run_flags "$@" || { cat "$TMP/out.txt"; return 1; }; }
# reject SUBJECT — make origin refuse a push whose last commit is SUBJECT
reject() {
  printf '#!/bin/sh\ncase "$(git log -1 --format=%%s "$3")" in "%s") exit 1;; esac\n' "$1" > "$ORIGIN/hooks/update"
  chmod +x "$ORIGIN/hooks/update"
}

echo "── batched: same result as single commits"
generated_volume single
check "single deploys" batched_ok 999
SINGLE_MAIN="$(tree main)"; SINGLE_PAGES="$(tree gh-pages)"
generated_volume batched
git remote set-url origin ../origin.git
check "over threshold deploys in batches" batched_ok 999 --batch-threshold 4
check "main matches" test "$(tree main)" = "$SINGLE_MAIN"
check "gh-pages matches" test "$(tree gh-pages)" = "$SINGLE_PAGES"
check "one commit per letter of assets" once main "Add b assets for volume 999"
check "one commit per letter of posts" once gh-pages "Add b posts for volume 999"
check "upper case id in its letter" once main "Add m assets for volume 999"
check "non-letter ids pushed" once main "Add other assets for volume 999"
check "empty letters skipped" says_not '=== c:'
check "posts never on main" not ever_on_main '^_posts/'
check "forms not on either branch" no_forms main
check "bibliography kept in main history" ever_on_main 'proceedings_cleaned.bib'
check "moves recorded as renames" test -n "$(git -C "$ORIGIN" log -M --diff-filter=R --format= --name-only main | grep baker26a-supp.zip)"
check "checkout left clean" clean

echo "── batched: push fails while pushing assets"
generated_volume fail_assets; reject "Add b assets for volume 999"
check "stops" flags_fail 999 --batched
check "says how to resume" says '--from-letter b$'
check "gh-pages not started" no_branch gh-pages
rm "$ORIGIN/hooks/update"
check "resuming too late stops" flags_fail 999 --from-letter n
check "and names what is missing" says 'assets/Moore26a'
check "and does not start gh-pages" no_branch gh-pages
check "resumes" batched_ok 999 --from-letter b
check "main matches" test "$(tree main)" = "$SINGLE_MAIN"
check "gh-pages matches, with earlier letters" test "$(tree gh-pages)" = "$SINGLE_PAGES"
check "no letter committed twice" once main "Add b assets for volume 999"
check "checkout left clean" clean

echo "── batched: push fails while pushing posts"
generated_volume fail_posts; reject "Add m posts for volume 999"
check "stops" flags_fail 999 --batched
check "says how to resume" says '999 --batched$'
check "generated posts kept" test -f _posts/2026-01-01-Moore26a.md
rm "$ORIGIN/hooks/update"
check "resumes" batched_ok 999 --batched
check "gh-pages matches" test "$(tree gh-pages)" = "$SINGLE_PAGES"
check "main matches" test "$(tree main)" = "$SINGLE_MAIN"
check "no letter committed twice" once gh-pages "Add b posts for volume 999"

echo "── batched: guards"
generated_volume corrected
git clone -q -b main "$ORIGIN" "$TMP/other"
( cd "$TMP/other"; git checkout -q -b gh-pages; git rm -rq .; mkdir _posts
  echo corrected > _posts/2026-01-01-baker26a.md; git add _posts; git commit -q -m fix; git push -q origin gh-pages )
check "corrected post stops the deploy" flags_fail 999 --batched
check "and is named" says '_posts/2026-01-01-baker26a.md'
check "and is not overwritten" test "$(git -C "$ORIGIN" show gh-pages:_posts/2026-01-01-baker26a.md)" = corrected
generated_volume wrong_branch; git checkout -q -b other
check "must start on main" flags_fail 999 --batched

echo
echo "  Results: ${PASS} passed, ${FAIL} failed"
[[ "$FAIL" -eq 0 ]]
