#!/usr/bin/env bash
# Eval stamps: the record that a suite passed on some content. scripts/run-evals.sh
# writes one after a full passing run; scripts/hooks/pre-push warns when a pushed
# branch has changed a suite's content and no stamp matches; scripts/audit-claims.sh
# checks a PR's head against them (an audit runs the head's copy beside the base's when
# eval_content_id changes: kit-pr-audit section 3). Source it; don't run it. All of them
# get the content's id from eval_content_id, so they can't disagree about what a run covered.
# The hook also takes the base of its review-round warning from eval_branch_base.
# shellcheck shell=bash

# eval_stamp_dir: the directory holding one file per suite, each line
# "<content id> <date> model=<m> judge=<m> runs=<n> claude=<version>" (no judge= on one from before
# 2026-12-09, judged by haiku: it still counts). It's in the shared git
# dir, so every worktree of the clone reads the same stamps and nothing needs
# ignoring. KIT_EVAL_STAMPS moves it (the tests do).
eval_stamp_dir() {
	local common
	if [ -n "${KIT_EVAL_STAMPS:-}" ]; then printf '%s\n' "$KIT_EVAL_STAMPS"; return 0; fi
	common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
	printf '%s\n' "$common/kit-eval-stamps"
}

# eval_suites <tree-ish>: the suites that tree holds, one per line: each plugin with an
# evals/ directory, then "cross-plugin" when there's an evals/ at the root.
eval_suites() {
	local p
	for p in $(git ls-tree -d --name-only "$1:plugins" 2>/dev/null); do
		if git cat-file -e "$1:plugins/$p/evals" 2>/dev/null; then printf '%s\n' "$p"; fi
	done
	if git cat-file -e "$1:evals" 2>/dev/null; then echo cross-plugin; fi
}

# eval_content_id <tree-ish> <suite>: an id for what that suite's run depends on.
#   a plugin: every file under plugins/<plugin>/ except its CHANGELOG.md and
#     plugin.json. A version that changes only those two needs no run (CLAUDE.md,
#     Releasing), and the bump is often committed after the run.
#   cross-plugin: the root evals/ and every skill's description line (what decides
#     which of two neighbouring skills loads).
# Fails when the tree has no such suite.
eval_content_id() {
	local tree=$1 suite=$2 tab
	tab=$(printf '\t')
	if [ "$suite" = cross-plugin ]; then
		git cat-file -e "$tree:evals" 2>/dev/null || return 1
		{
			git ls-tree -r "$tree:evals"
			git -c grep.lineNumber=false -c grep.column=false grep --no-color -G -h '^description:' "$tree" -- ':(glob)plugins/*/skills/*/SKILL.md' || true
		} | git hash-object --stdin
	else
		git cat-file -e "$tree:plugins/$suite" 2>/dev/null || return 1
		git ls-tree -r "$tree:plugins/$suite" \
			| { grep -vE "$tab(CHANGELOG\\.md|\\.claude-plugin/plugin\\.json)\$" || true; } \
			| git hash-object --stdin
	fi
}

# eval_worktree_tree <repo root>: a tree object for plugins/ and evals/ as the working
# tree has them now (uncommitted and untracked files included, ignored ones not), on
# top of HEAD. It uses a throwaway index, so the real one isn't touched. The id of a
# run made before the commit then equals the id of the commit.
eval_worktree_tree() {
	local root=$1 tmp tree rc
	tmp=$(mktemp -d "${TMPDIR:-/tmp}/kit-eval-index.XXXXXX") || return 1
	tree=$(
		cd "$root" || exit 1
		export GIT_INDEX_FILE="$tmp/index"
		git read-tree HEAD 2>/dev/null || true
		git add -A -- plugins >/dev/null 2>&1 || exit 1
		if [ -d evals ]; then git add -A -- evals >/dev/null 2>&1 || exit 1; fi
		git write-tree
	)
	rc=$?
	rm -rf "$tmp"
	[ $rc -eq 0 ] && [ -n "$tree" ] || return 1
	printf '%s\n' "$tree"
}

# eval_branch_base <commit> <remote>: the commit where a branch left that remote's
# default branch (the merge base with <remote>/HEAD, else its main or master). A remote
# with none of those here (a URL no remote has, one never fetched) is compared with
# origin's. Fails, printing nothing, when there's no such branch to compare with.
eval_branch_base() {
	local tip=$1 remote=$2 head b
	head=$(git symbolic-ref -q "refs/remotes/$remote/HEAD" 2>/dev/null) || head=""
	for b in "$head" "refs/remotes/$remote/main" "refs/remotes/$remote/master" \
		refs/remotes/origin/HEAD refs/remotes/origin/main refs/remotes/origin/master; do
		if [ -z "$b" ] || ! git rev-parse -q --verify "$b^{commit}" >/dev/null 2>&1; then continue; fi
		if b=$(git merge-base "$tip" "$b" 2>/dev/null); then printf '%s\n' "$b"; return 0; fi
	done
	return 1
}

# eval_suite_states <tree-ish> <stamp dir> [<base>...]: where each suite the tree holds
# stands, one line per suite, TAB-separated:
#   <suite> <state> <content id, or - when it can't be read> <the stamp that matches, less its id>
# state is one of:
#   unchanged   its content is what one of the bases has: this branch changed nothing
#               a run depends on. With no base given, no suite is unchanged.
#   stamped     a passing run is on record for this content
#   unstamped   changed, and no run on record: the run the pre-push hook asks for
#   unreadable  the content id couldn't be computed
# The pre-push hook (the pushed commit, against where it left the default branch),
# run-evals.sh --unstamped (the working tree, against the same), and audit-claims.sh
# (a PR's head, against where it left the PR's base) all ask here, so "which suites
# still need a run" has one answer.
eval_suite_states() {
	local tip=$1 stamps=$2 suite id b state line
	shift 2
	for suite in $(eval_suites "$tip"); do
		if ! id=$(eval_content_id "$tip" "$suite"); then
			printf '%s\tunreadable\t-\t\n' "$suite"; continue
		fi
		state=unstamped line=""
		for b in "$@"; do
			if [ "$(eval_content_id "$b" "$suite" 2>/dev/null)" = "$id" ]; then state=unchanged; break; fi
		done
		if [ "$state" = unstamped ]; then
			line=$(grep -h "^$id " "$stamps/$suite" 2>/dev/null | tail -1) || line=""
			[ -z "$line" ] || state=stamped
		fi
		printf '%s\t%s\t%s\t%s\n' "$suite" "$state" "$id" "${line#* }"
	done
}
