#!/usr/bin/env bash
# =============================================================================
# update_pr_template.sh — Sync the correct PR template onto volume clones
# =============================================================================
#
# Two templates, two life stages:
#   unpublished (no gh-pages): Initial Submission on main
#     ← papersite/templates/pull_request_template_intake.md
#       (same content as proceedings-template/.github/pull_request_template.md)
#   published (has gh-pages): Paper Edit on main and gh-pages
#     ← papersite/templates/pull_request_template.md
#
# Usage:
#   bin/update_pr_template.sh [--dry-run] [--clones-dir DIR] [VOLUME...]
#
# With no VOLUME args, processes every vNNN/rNNN clone under --clones-dir
# (default: parent of papersite, usually ~/mlresearch).
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PAPERSITE_ROOT="${PAPERSITE_ROOT:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
CLONES_DIR="$(cd "${PAPERSITE_ROOT}/.." && pwd)"
DRY_RUN=0
VOLUMES=()

EDIT_TEMPLATE="${PAPERSITE_ROOT}/templates/pull_request_template.md"
INTAKE_TEMPLATE="${PAPERSITE_ROOT}/templates/pull_request_template_intake.md"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    --clones-dir) CLONES_DIR="$(cd "$2" && pwd)"; shift 2 ;;
    -h|--help)
      sed -n '2,20p' "$0"
      exit 0
      ;;
    *)
      VOLUMES+=("$1")
      shift
      ;;
  esac
done

if [[ ! -f "$EDIT_TEMPLATE" ]]; then
  echo "Error: missing Paper Edit template at $EDIT_TEMPLATE" >&2
  exit 1
fi
if [[ ! -f "$INTAKE_TEMPLATE" ]]; then
  echo "Error: missing intake template at $INTAKE_TEMPLATE" >&2
  exit 1
fi

if [[ ${#VOLUMES[@]} -eq 0 ]]; then
  for d in "${CLONES_DIR}"/v[0-9]* "${CLONES_DIR}"/r[0-9]*; do
    [[ -d "${d}/.git" ]] || continue
    base="$(basename "$d")"
    [[ "$base" == *permissions* ]] && continue
    VOLUMES+=("$base")
  done
fi

ok=0
skipped=0
failed=0
failed_list=()

has_branch() {
  local dir="$1" branch="$2"
  git -C "$dir" show-ref --verify --quiet "refs/heads/${branch}" \
    || git -C "$dir" show-ref --verify --quiet "refs/remotes/origin/${branch}"
}

default_branch() {
  local dir="$1"
  if git -C "$dir" show-ref --verify --quiet refs/heads/main \
    || git -C "$dir" show-ref --verify --quiet refs/remotes/origin/main; then
    echo main
  elif git -C "$dir" show-ref --verify --quiet refs/heads/master \
    || git -C "$dir" show-ref --verify --quiet refs/remotes/origin/master; then
    echo master
  else
    echo ""
  fi
}

# Apply TEMPLATE onto BRANCH of DIR; commit+push unless dry-run.
# Leaves the repo on ORIG_BRANCH afterwards.
sync_branch() {
  local dir="$1" branch="$2" template="$3" msg="$4" orig_branch="$5"
  local volname existing

  volname="$(basename "$dir")"
  git -C "$dir" fetch origin "$branch" -q 2>/dev/null || true

  if ! git -C "$dir" checkout -B "$branch" "origin/${branch}" -q 2>/dev/null; then
    if ! git -C "$dir" checkout "$branch" -q 2>/dev/null; then
      echo "[$volname] cannot checkout $branch"
      return 1
    fi
    git -C "$dir" reset --hard "origin/${branch}" -q 2>/dev/null || true
  fi

  existing="$(git -C "$dir" show "${branch}:.github/pull_request_template.md" 2>/dev/null || true)"
  if [[ "$existing" == "$(cat "$template")" ]]; then
    git -C "$dir" checkout "$orig_branch" -q 2>/dev/null || true
    return 2  # skipped (up to date)
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[$volname] dry-run: would update $branch ← $(basename "$template")"
    git -C "$dir" checkout "$orig_branch" -q 2>/dev/null || true
    return 0
  fi

  mkdir -p "${dir}/.github"
  cp "$template" "${dir}/.github/pull_request_template.md"
  git -C "$dir" add .github/pull_request_template.md
  if git -C "$dir" diff --cached --quiet; then
    git -C "$dir" checkout "$orig_branch" -q 2>/dev/null || true
    return 2
  fi
  git -C "$dir" commit -m "$msg" -q
  if ! git -C "$dir" push origin "$branch" -q; then
    echo "[$volname] push failed ($branch)"
    git -C "$dir" checkout "$orig_branch" -q 2>/dev/null || true
    return 1
  fi
  echo "[$volname] ✓ updated $branch ← $(basename "$template")"
  git -C "$dir" checkout "$orig_branch" -q 2>/dev/null || true
  return 0
}

for vol in "${VOLUMES[@]}"; do
  dir="${CLONES_DIR}/${vol}"
  if [[ ! -d "${dir}/.git" ]]; then
    echo "[$vol] skip - no local clone"
    skipped=$((skipped + 1))
    continue
  fi

  orig_branch="$(git -C "$dir" symbolic-ref --short HEAD 2>/dev/null || echo "HEAD")"
  # Stash local dirt so checkout cannot fail mid-fleet worktrees
  stashed=0
  if [[ -n "$(git -C "$dir" status --porcelain 2>/dev/null)" ]]; then
    if [[ "$DRY_RUN" -eq 0 ]]; then
      git -C "$dir" stash push -u -m "update_pr_template.sh autosave" -q && stashed=1 || true
    fi
  fi

  def="$(default_branch "$dir")"
  if [[ -z "$def" ]]; then
    echo "[$vol] skip - no main/master"
    skipped=$((skipped + 1))
    [[ "$stashed" -eq 1 ]] && git -C "$dir" stash pop -q || true
    continue
  fi

  if has_branch "$dir" gh-pages; then
    # Published: Paper Edit on default + gh-pages
    rc1=0; rc2=0
    sync_branch "$dir" "$def" "$EDIT_TEMPLATE" \
      "Update pull request template (paper edit)" "$orig_branch" || rc1=$?
    sync_branch "$dir" gh-pages "$EDIT_TEMPLATE" \
      "Update pull request template (paper edit)" "$orig_branch" || rc2=$?
    # 0 ok, 2 skip, 1 fail
    if [[ "$rc1" -eq 1 || "$rc2" -eq 1 ]]; then
      failed=$((failed + 1))
      failed_list+=("$vol")
    elif [[ "$rc1" -eq 2 && "$rc2" -eq 2 ]]; then
      skipped=$((skipped + 1))
    else
      ok=$((ok + 1))
    fi
  else
    # Unpublished: intake on default only — never Paper Edit
    rc=0
    sync_branch "$dir" "$def" "$INTAKE_TEMPLATE" \
      "Restore initial-submission PR template for unpublished volume" \
      "$orig_branch" || rc=$?
    if [[ "$rc" -eq 1 ]]; then
      failed=$((failed + 1))
      failed_list+=("$vol")
    elif [[ "$rc" -eq 2 ]]; then
      skipped=$((skipped + 1))
    else
      ok=$((ok + 1))
    fi
  fi

  git -C "$dir" checkout "$orig_branch" -q 2>/dev/null || true
  if [[ "$stashed" -eq 1 ]]; then
    git -C "$dir" stash pop -q 2>/dev/null || true
  fi
done

echo ""
echo "========================================"
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "Dry-run complete: $ok would update, $skipped skipped"
else
  echo "Complete: $ok updated, $skipped skipped"
fi
[[ "$failed" -gt 0 ]] && echo "Failed ($failed): ${failed_list[*]}"
echo "========================================"
[[ "$failed" -eq 0 ]]
