#!/bin/bash

# ============================================================================
# Deploy Volume Script - PMLR Two-Branch Deployment Strategy
# ============================================================================
#
# PURPOSE:
#   Deploys a PMLR volume using a two-branch strategy that separates:
#   - main branch: Contains only PDFs (assets/) and README.md
#   - gh-pages branch: Contains only Jekyll site files (for GitHub Pages)
#
# USAGE:
#   cd ~/mlresearch/vNNN        # MUST run from volume directory
#   ../papersite/bin/deploy_volume.sh NNN
#   ../papersite/bin/deploy_volume.sh NNN --dry-run   # plan only, changes nothing
#
# FLAGS (CIP-0007):
#   --dry-run             Print the plan and per-letter counts; no commits or pushes
#   --batched             Deploy in letter batches (dry-run only for now)
#   --batch-threshold N   Batch when max(assets, posts) > N (default 500)
#   --from-letter X       Resume a batched deploy at letter X (implies --batched)
#
# WHAT THIS SCRIPT DOES:
#   0. Removes signed permission forms from both branches, moving any on disk
#      to ../vNNNpermissions, and stops if other files look like forms
#   1. Commits all generated files (Jekyll + assets) to main branch
#   2. Creates/updates gh-pages branch with Jekyll files (removes assets)
#   3. Cleans main branch to keep assets, README.md, and the Paper Edit PR template
#   4. Pushes both branches to GitHub
#
# WHY TWO BRANCHES?
#   - GitHub Pages (gh-pages) serves the website without large PDF files
#   - Main branch serves PDFs via raw.githubusercontent.com URLs
#   - Keeps repository sizes manageable and hosting efficient
#   - At publish time the intake PR template is replaced by the Paper Edit
#     template on both branches (see papersite/templates/pull_request_template.md)
#
# REQUIREMENTS:
#   - Must be run from a volume directory (e.g., v278/)
#   - Volume must have been processed with create_volume.rb
#   - Git repository must be initialized and have a remote
#
# WARNING:
#   This script PUSHES to GitHub! Make sure you're ready to publish.
#
# ============================================================================

set -e  # Exit on any error

usage() {
    echo "Usage: $0 <volume_number> [flags]"
    echo "Example: $0 278 --dry-run"
    echo ""
    echo "Flags:"
    echo "  --dry-run             Print the plan and per-letter counts; change nothing"
    echo "  --batched             Deploy in letter batches (dry-run only for now)"
    echo "  --batch-threshold N   Batch when max(assets, posts) > N (default 500)"
    echo "  --from-letter X       Resume a batched deploy at letter X (implies --batched)"
    echo ""
    echo "This script must be run from the volume directory:"
    echo "  cd ~/mlresearch/v278"
    echo "  ../papersite/bin/deploy_volume.sh 278"
}

usage_error() {
    echo "Error: $1"
    echo ""
    usage
    exit 1
}

VOLUME_NUMBER=""
DRY_RUN=0
FORCE_BATCHED=0
BATCH_THRESHOLD=500
FROM_LETTER=""

while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --batched) FORCE_BATCHED=1 ;;
        --batch-threshold)
            [[ "${2:-}" =~ ^[0-9]+$ ]] || usage_error "--batch-threshold needs a whole number"
            BATCH_THRESHOLD=$2
            shift ;;
        --from-letter)
            FROM_LETTER=$(printf '%s' "${2:-}" | tr '[:upper:]' '[:lower:]')
            [[ "$FROM_LETTER" =~ ^[abcdefghijklmnopqrstuvwxyz]$ ]] || usage_error "--from-letter needs a single letter, a to z"
            FORCE_BATCHED=1
            shift ;;
        -h|--help) usage; exit 0 ;;
        -*) usage_error "Unknown flag: $1" ;;
        *)
            [ -z "$VOLUME_NUMBER" ] || usage_error "Unexpected argument: $1"
            VOLUME_NUMBER=$1 ;;
    esac
    shift
done

[ -n "$VOLUME_NUMBER" ] || usage_error "Volume number required"

# Safety Check 1: Verify we're in a git repository
if [ ! -d ".git" ]; then
    echo "Error: Not in a git repository"
    echo "This script must be run from the root of a volume repository (e.g., v278/)"
    exit 1
fi

# Safety Check 2: Verify expected files exist (created by create_volume.rb)
if [ ! -d "_posts" ] || [ ! -f "_config.yml" ] || [ ! -d "assets" ]; then
    echo "Error: Missing expected files (_posts/, _config.yml, assets/)"
    echo "Have you run create_volume.rb to generate the Jekyll site?"
    exit 1
fi

# Safety Check 3: Verify we're not in the papersite directory
if [ -f "lib/create_volume.rb" ]; then
    echo "Error: This script should not be run from the papersite directory"
    echo "Please cd to the volume directory (e.g., cd ~/mlresearch/v278)"
    exit 1
fi

# Safety Check 4: Verify git remote exists
if ! git remote get-url origin &>/dev/null; then
    echo "Error: No git remote 'origin' configured"
    echo "Please set up a remote before deploying"
    exit 1
fi

# ============================================================================
# Deploy plan: single commit or letter batches (CIP-0007)
# ============================================================================

# Paper ids, one per line. An asset is a paper's entry in assets/; a post is
# _posts/YYYY-MM-DD-<paper id>.md. Both start with the same letter for a paper.
list_asset_ids() { ls assets; }
list_post_ids() { ls _posts | sed -nE 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}-//p'; }

# Read ids on stdin and print "<letter> <count>" for a to z, then "other" for
# ids that start with anything else.
count_by_letter() {
    LC_ALL=C awk '
        { c = tolower(substr($0, 1, 1)); if (c !~ /[a-z]/) c = "other"; n[c]++ }
        END {
            for (i = 1; i <= 26; i++) { c = substr("abcdefghijklmnopqrstuvwxyz", i, 1); print c, n[c] + 0 }
            print "other", n["other"] + 0
        }'
}

ASSET_COUNT=$(list_asset_ids | wc -l | tr -d ' ')
POST_COUNT=$(list_post_ids | wc -l | tr -d ' ')

if [ "$FORCE_BATCHED" = 1 ]; then
    DEPLOY_MODE=batched
    MODE_REASON="requested"
elif [ "$ASSET_COUNT" -gt "$BATCH_THRESHOLD" ] || [ "$POST_COUNT" -gt "$BATCH_THRESHOLD" ]; then
    DEPLOY_MODE=batched
    MODE_REASON="over threshold $BATCH_THRESHOLD"
else
    DEPLOY_MODE=single
    MODE_REASON="threshold $BATCH_THRESHOLD"
fi

print_plan() {
    echo "Volume $VOLUME_NUMBER deploy plan (dry run: nothing is changed)"
    echo "  assets: $ASSET_COUNT"
    echo "  posts:  $POST_COUNT"
    echo "  mode:   $DEPLOY_MODE ($MODE_REASON)"
    [ -z "$FROM_LETTER" ] || echo "  resume: from letter $FROM_LETTER"
    echo ""
    printf '  %-6s  %6s  %6s\n' letter assets posts
    paste -d' ' <(list_asset_ids | count_by_letter) <(list_post_ids | count_by_letter) |
        awk '$2 + $4 > 0 { printf "  %-6s  %6d  %6d%s\n", $1, $2, $4, ($2 != $4 ? "  (differ)" : "") }'
    echo ""
    echo "  steps:"
    echo "    0. main:     remove permission forms"
    if [ "$DEPLOY_MODE" = batched ]; then
        local range="${FROM_LETTER:-a}-z"
        echo "    1. main:     commit and push assets, one push per letter ($range)"
        echo "    2. gh-pages: commit and push site files"
        echo "    3. gh-pages: commit and push posts, one push per letter ($range)"
        echo "    4. gh-pages: remove .bib files if present"
        echo "    5. main:     remove site files; keep assets and README"
        echo ""
        echo "  Batched deployment is not available yet; this shows what it will do."
    else
        echo "    1. main:     commit all files"
        echo "    2. gh-pages: remove assets and permission forms; push"
        echo "    3. gh-pages: remove .bib files if present; push"
        echo "    4. main:     remove site files; keep assets and README; push"
    fi
}

if [ "$DRY_RUN" = 1 ]; then
    print_plan
    exit 0
fi

if [ "$FORCE_BATCHED" = 1 ]; then
    echo "Error: batched deployment is not available yet. Use --dry-run to see the plan."
    exit 1
fi

echo "=========================================="
echo "PMLR Volume Deployment"
echo "=========================================="
echo "Volume: $VOLUME_NUMBER"
echo "Directory: $(pwd)"
echo "Remote: $(git remote get-url origin)"
echo ""
echo "This will:"
echo "  0. Move permission forms out of the repository, to ../vNNNpermissions"
echo "  1. Commit Jekyll files and assets to main"
echo "  2. Create/update gh-pages with Jekyll files only"
echo "  3. Clean main to keep only assets and README"
echo "  4. PUSH both branches to GitHub"
echo ""
if [ "$DEPLOY_MODE" = batched ]; then
    echo "Warning: this volume is over the batch threshold ($BATCH_THRESHOLD), but batched"
    echo "deployment is not available yet. It will be pushed as single commits, which"
    echo "GitHub may reject or time out."
    echo ""
fi
if [[ "${SKIP_CONFIRM:-}" != "1" ]]; then
    read -p "Continue? (yes/no): " -r
    if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
        echo "Deployment cancelled"
        exit 0
    fi
fi

echo ""
echo "Deploying volume $VOLUME_NUMBER..."

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PAPERSITE_ROOT="${PAPERSITE_ROOT:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
EDIT_PR_TEMPLATE="${PAPERSITE_ROOT}/templates/pull_request_template.md"

# ============================================================================
# Permission forms
# ============================================================================
# Signed author agreements must never reach a published branch. gh-pages is
# created from main, so any form tracked on main would be published with it.
# Deleting the folder by hand is not enough: the deletion has to be committed.
#
# Keep these patterns in step with PERMISSION_* in lib/check_volume.rb.

FORMS_DIR="../v${VOLUME_NUMBER#v}permissions"

PERMISSION_FORM_PATHS=(
    ':(top,icase,glob)*permission*/**'
    ':(top,icase,glob)*consent*/**'
    ':(top,icase,glob)*agreement*/**'
    ':(top,icase,glob)copyright*/**'
    ':(top,icase,glob)**/*permission.*'
    ':(top,icase,glob)**/*permissions.*'
    ':(top,exclude,glob)_posts/**'
)

# Anything else that looks like a form stops the deployment for a person to check.
SUSPECT_FORM_PATHS=(
    ':(top,icase)*permission*'
    ':(top,icase)*consent*'
    ':(top,icase)*agreement*'
    ':(top,icase)*copyright*'
    ':(top,exclude,glob)_posts/**'
    ':(top,exclude,glob)assets/**'
)

# Stop tracking forms on the current branch, moving any still on disk to
# FORMS_DIR (outside the repository) so that no signed copy is lost.
strip_permission_forms() {
    local path dest count=0 suspects
    while IFS= read -r -d '' path; do
        if [ -f "$path" ]; then
            mkdir -p "$FORMS_DIR"
            dest="$FORMS_DIR/$(basename "$path")"
            if [ -e "$dest" ] && ! cmp -s "$path" "$dest"; then
                # A different form of the same name: keep both
                dest="$FORMS_DIR/$(git hash-object "$path" | cut -c1-12)-$(basename "$path")"
            fi
            cp -p "$path" "$dest"
            cmp -s "$path" "$dest"
            rm "$path"
        fi
        git rm -q --cached -- "$path"
        count=$((count + 1))
    done < <(git ls-files -z -- "${PERMISSION_FORM_PATHS[@]}")

    if [ "$count" -gt 0 ]; then
        echo "  → Removed $count permission form file(s) from this branch"
        echo "    Files that were on disk are now in $FORMS_DIR"
    else
        echo "  → No permission forms tracked"
    fi

    suspects=$(git ls-files -- "${SUSPECT_FORM_PATHS[@]}")
    if [ -n "$suspects" ]; then
        echo "Error: these tracked files may be permission forms:"
        echo "$suspects" | sed 's/^/  /'
        echo "Remove or rename them, commit, and deploy again."
        echo "This branch ($(git symbolic-ref --short HEAD)) has not been pushed."
        exit 1
    fi
}

# ============================================================================
# Phase 1: Commit Everything to Main Branch
# ============================================================================

# Step 0: Remove permission forms before anything is committed or branched
echo "Step 0: Removing permission forms from main..."
strip_permission_forms

# Step 1: Stage all generated files (Jekyll + assets + BibTeX)
echo "Step 1: Staging generated files on main branch..."
git add _posts/ Gemfile *.bib _config.yml README.md index.html
git add assets/ 2>/dev/null || true

# Step 2: Switch to Paper Edit PR template (publish cutover from intake)
echo "Step 2: Adding Paper Edit pull request template..."
mkdir -p .github
cp "$EDIT_PR_TEMPLATE" .github/pull_request_template.md

# Step 3: Commit everything to main
echo "Step 3: Committing all files to main..."
git add .github/pull_request_template.md
git commit -m "Add volume $VOLUME_NUMBER content and assets"

# ============================================================================
# Phase 2: Create gh-pages Branch (Jekyll Site Only)
# ============================================================================

# Step 4: Switch to or create gh-pages branch
echo "Step 4: Switching to gh-pages branch..."
if git show-ref --verify --quiet refs/heads/gh-pages; then
    echo "  → Using existing gh-pages branch"
    git checkout gh-pages
else
    echo "  → Creating new gh-pages branch"
    git checkout -b gh-pages
fi

# Step 5: Remove assets from gh-pages (GitHub Pages doesn't need PDFs)
echo "Step 5: Removing assets from gh-pages..."
echo "  → PDFs will be served from main branch only"
git rm -r assets/ 2>/dev/null || true

# Step 5a: Apply the same check to gh-pages, which may be an existing branch
echo "Step 5a: Removing permission forms from gh-pages..."
strip_permission_forms

# Step 5b: CIP-000A — posts lint workflow on gh-pages (where _posts live)
# Source of truth: papersite .github/workflows/pmlint-posts-volume-example.yml
echo "Step 5b: Installing pmlint posts workflow on gh-pages..."
if [[ -x "${PAPERSITE_ROOT}/bin/install_volume_workflows.sh" ]] || \
   [[ -f "${PAPERSITE_ROOT}/bin/install_volume_workflows.sh" ]]; then
    bash "${PAPERSITE_ROOT}/bin/install_volume_workflows.sh" posts .
    git add .github/workflows/pmlint-posts.yml
else
    echo "  → Warning: install_volume_workflows.sh missing; skip posts workflow"
fi
# Keep Paper Edit template on gh-pages (intake → edit cutover at publish)
mkdir -p .github
cp "$EDIT_PR_TEMPLATE" .github/pull_request_template.md
git add .github/pull_request_template.md

# Step 6: Commit and push gh-pages
echo "Step 6: Pushing gh-pages to GitHub..."
git commit -m "Remove assets from volume $VOLUME_NUMBER gh-pages; add pmlint posts CI" || echo "  → No changes to commit"
git push origin gh-pages

# Step 6b: Remove bib files from gh-pages
# The bib files (including _clean and _cleaned variants) are now preserved in
# git history above. Removing them here prevents editors from mistakenly editing
# them — the rendered site is driven by _posts/*.md, not the bib files.
echo "Step 6b: Removing bib files from gh-pages (preserved in git history)..."
bib_files_present=$(git ls-files '*.bib')
if [ -n "$bib_files_present" ]; then
    git rm *.bib
    git commit -m "Remove bib files from gh-pages for volume $VOLUME_NUMBER - retrieve via git history if needed"
    git push origin gh-pages
    echo "  → Bib files removed. Retrieve with: git show <commit>:v$VOLUME_NUMBER.bib"
else
    echo "  → No bib files tracked on gh-pages, skipping"
fi

# ============================================================================
# Phase 3: Clean Main Branch (Assets + README + Paper Edit PR template)
# ============================================================================

# Step 7: Return to main branch
echo "Step 7: Returning to main branch..."
git checkout main

# Step 8: Remove Jekyll files from main (keep assets, README, Paper Edit template)
echo "Step 8: Cleaning main branch..."
echo "  → Removing Jekyll files (keeping assets, README, and Paper Edit PR template)"
git rm -r _posts/ Gemfile *.bib _config.yml index.html 2>/dev/null || true
git rm -r .github/ 2>/dev/null || true
mkdir -p .github
cp "$EDIT_PR_TEMPLATE" .github/pull_request_template.md
git add .github/pull_request_template.md

# Step 9: Commit and push cleaned main branch
echo "Step 9: Pushing cleaned main to GitHub..."
git commit -a -m "Clean main branch - keep assets, README, and Paper Edit PR template for volume $VOLUME_NUMBER"
git push origin main

# ============================================================================
# Deployment Complete
# ============================================================================

echo ""
echo "=========================================="
echo "✓ Deployment Complete!"
echo "=========================================="
echo "Volume: $VOLUME_NUMBER"
echo ""
echo "Branch Structure:"
echo "  • main branch: Assets (PDFs) + README.md + Paper Edit PR template"
echo "  • gh-pages branch: Jekyll site files (bib files removed, preserved in git history)"
echo ""
echo "GitHub Pages will be available at:"
echo "  https://mlresearch.github.io/v$VOLUME_NUMBER/"
echo ""

