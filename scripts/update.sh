#!/usr/bin/env bash
# Bring this Mac up to date with the team config: check out main, pull the
# reviewed flake.lock, and apply it with install.sh.
# This never bumps flake inputs — that's nix:upgrade / /nix-upgrade, via a PR.
#
# Usage: update.sh [--reapply]
#   --reapply  apply even when main is already current (e.g. after editing a
#              user-*-configuration.nix file), without asking.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

REAPPLY=false
[ "${1:-}" = "--reapply" ] && REAPPLY=true

# Personal files (host-info, git-info, user-*-configuration.nix) are
# skip-worktree, so they never show up here and carry through untouched.
if [ -n "$(git status --porcelain)" ]; then
    echo "Uncommitted changes in $REPO_ROOT:"
    git status --short
    echo ""
    echo "Commit or stash them, then re-run."
    exit 1
fi

branch="$(git rev-parse --abbrev-ref HEAD)"
if [ "$branch" != "main" ]; then
    echo "Leaving branch '$branch' (untouched) and switching to main."
    git checkout main
fi

before="$(git rev-parse HEAD)"
# --ff-only refuses a diverged local main rather than merging or resetting it.
if ! git pull --ff-only; then
    echo ""
    echo "Could not fast-forward main. Local commits not on origin/main:"
    git log --oneline origin/main..main
    exit 1
fi

if [ "$(git rev-parse HEAD)" = "$before" ]; then
    echo "main is already current."
    if [ "$REAPPLY" = false ]; then
        if [ -t 0 ]; then
            read -r -p "Re-apply the config anyway? [y/N] " answer
            [[ "$answer" =~ ^[Yy]$ ]] || exit 0
        else
            echo "Nothing to apply (pass --reapply to apply anyway)."
            exit 0
        fi
    fi
else
    echo ""
    echo "New on main:"
    git log --oneline "$before"..HEAD
fi

echo ""
echo "Applying with install.sh — tap Touch ID when prompted."
exec "$REPO_ROOT/scripts/install.sh"
