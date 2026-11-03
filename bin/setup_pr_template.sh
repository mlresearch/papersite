#!/bin/bash
# Install the Paper Edit PR template on a *published* volume (main + gh-pages).
# For unpublished volumes, use: bin/update_pr_template.sh VOLUME
#
# Usage (from anywhere):
#   bin/setup_pr_template.sh vNNN
#
# Requires the volume clone under the sibling mlresearch directory and a
# gh-pages branch. Does not install the intake/initial-submission template.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PAPERSITE_ROOT="${PAPERSITE_ROOT:-$(cd "${SCRIPT_DIR}/.." && pwd)}"

if [[ $# -eq 0 ]]; then
  echo "Usage: $0 <volume_name>"
  echo "Example: $0 v278"
  echo ""
  echo "For unpublished volumes (no gh-pages), run:"
  echo "  $SCRIPT_DIR/update_pr_template.sh <volume_name>"
  exit 1
fi

volume_name=$1
CLONES_DIR="$(cd "${PAPERSITE_ROOT}/.." && pwd)"
dir="${CLONES_DIR}/${volume_name}"

if [[ ! -d "${dir}/.git" ]]; then
  echo "Error: no clone at $dir"
  exit 1
fi

expected_remote="git@github.com:mlresearch/${volume_name}.git"
actual_remote="$(git -C "$dir" remote get-url origin 2>/dev/null || true)"
if [[ "$actual_remote" != "$expected_remote" ]]; then
  echo "Error: origin is '$actual_remote' (expected $expected_remote)"
  exit 1
fi

if ! git -C "$dir" show-ref --verify --quiet refs/heads/gh-pages \
  && ! git -C "$dir" show-ref --verify --quiet refs/remotes/origin/gh-pages; then
  echo "Error: $volume_name has no gh-pages branch (unpublished)."
  echo "Use: $SCRIPT_DIR/update_pr_template.sh $volume_name"
  exit 1
fi

exec "$SCRIPT_DIR/update_pr_template.sh" "$volume_name"
