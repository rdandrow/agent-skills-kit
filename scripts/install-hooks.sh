#!/usr/bin/env bash
# Install this repo's git hooks for the whole clone (all its worktrees). Run once per
# clone, and once more after a release of this script adds a hook (the pre-commit hook
# came after the pre-push one: a clone set up before it has only the first).
#
# core.hooksPath points at an absolute directory in the shared git dir, holding a small
# stub per hook. Each stub runs the hook from whichever checkout is committing or
# pushing. A relative core.hooksPath would be resolved per worktree and skip the hook
# without a word on a branch that lacks it.
#   pre-push    scripts/hooks/pre-push: the names scan and check.sh on what is pushed.
#               The stub REFUSES the push if the checkout has no hook script (a branch
#               cut before the hook existed), instead of silently running nothing.
#   pre-commit  scripts/hooks/pre-commit: `scripts/check.sh --fast` before each commit.
#               In a checkout with no such script the commit goes ahead unchecked:
#               nothing is published by a commit, and the push is still checked.
set -euo pipefail

root=$(git rev-parse --show-toplevel)
common=$(git rev-parse --path-format=absolute --git-common-dir)
hooks=$common/kit-hooks
mkdir -p "$hooks"
cat >"$hooks/pre-push" <<'STUB'
#!/usr/bin/env bash
# Installed by agent-skills-kit scripts/install-hooks.sh. Runs the checkout's own hook.
root=$(git rev-parse --show-toplevel) || exit 1
hook=$root/scripts/hooks/pre-push
if [ ! -x "$hook" ]; then
	echo "✘ pre-push: $hook is missing in this checkout. Refusing to push unscanned." >&2
	echo "  Rebase the branch onto main (which has the hook), then push again." >&2
	exit 1
fi
exec "$hook" "$@"
STUB
cat >"$hooks/pre-commit" <<'STUB'
#!/usr/bin/env bash
# Installed by agent-skills-kit scripts/install-hooks.sh. Runs the checkout's own hook.
root=$(git rev-parse --show-toplevel) || exit 1
hook=$root/scripts/hooks/pre-commit
# A branch cut before this hook existed: nothing to run, and the push is still checked.
[ -x "$hook" ] || exit 0
exec "$hook" "$@"
STUB
chmod +x "$hooks/pre-push" "$hooks/pre-commit" "$root"/scripts/hooks/*
git config core.hooksPath "$hooks"
[ -f "$("$root"/scripts/scan-terms.sh --terms-path)" ] \
	|| echo "⚠ no .forbidden-terms yet: create it in the main clone, or every commit and push will be refused (see CLAUDE.md)"
echo "✔ hooks installed (pre-commit, pre-push): core.hooksPath = $hooks"
