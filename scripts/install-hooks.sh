#!/usr/bin/env bash
# Point this clone's git hooks at scripts/hooks/ (pre-push runs the forbidden-terms
# scan over pushed commits, then scripts/check.sh). Run once per clone. Worktrees of
# the same clone share the setting.
set -euo pipefail

root=$(git rev-parse --show-toplevel)
cd "$root"
chmod +x scripts/hooks/*
git config core.hooksPath scripts/hooks
[ -f "$(scripts/scan-terms.sh --terms-path)" ] \
	|| echo "⚠ no .forbidden-terms yet: create it in the main clone, or every push will be refused (see CLAUDE.md)"
echo "✔ hooks installed: core.hooksPath = scripts/hooks"
