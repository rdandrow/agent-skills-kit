#!/usr/bin/env bash
# A worktree of this repo, ready to work in, in one command: fetch, `git worktree
# add`, and `npm ci` (the pinned CLI, for the evals and `claude plugin validate`).
#
# Usage:
#   scripts/kit-worktree.sh <dir> <branch> [<start>]    # a branch to work on
#   scripts/kit-worktree.sh <dir> --detach <commit>     # a commit to read, run, or measure
#
# <dir> is where the worktree goes: an absolute path that doesn't exist yet (or is an
# empty directory), which the caller names: the session's scratchpad, or a `mktemp -d`.
# Never a fixed path under /tmp, which another session may be using.
#   <branch>  a new branch is cut from <start> (default: origin's default branch, as
#             just fetched) with --no-track, so a later `git push -u` sets its upstream
#             and it never tracks the base. A branch that already exists is checked out
#             as it is, and one that only origin has (a PR pushed from another clone,
#             a Dependabot branch) becomes a local branch at origin's, tracking it:
#             naming a <start> for either is refused, since it wouldn't be used. A
#             name origin had and has deleted (a stale tracking ref) is a new branch.
#   --detach  no branch: for an eval run, a measurement, or reading a PR's head, where
#             nothing is committed.
#
# Branch work happens in a worktree here because another session can be working in
# the main checkout: switching its branch once put that session's commit on the wrong
# branch. Nothing gitignored needs copying in: from a linked worktree scan-terms.sh
# reads the main clone's .forbidden-terms, and the eval stamps, the review rounds, and the git hooks are in
# the shared git directory. That covers check.sh, the pre-push hook, and the evals. The
# harvest scripts (scan, cleanup, sync) read their local files from the checkout they
# run in: run those from the main clone.
#
# It changes nothing but the new worktree, its branch (and the remote-tracking refs the fetch
# updates). A fetch that fails stops it: the default start would be a stale copy of the
# base. So does a failed `git ls-remote` when <branch> has a tracking ref: whether origin
# still has it is then unknown. When `npm ci` fails the worktree stays, and it says so.
#
# Environment (for the tests): KIT_WORKTREE_NPM, the npm to run (default: npm on PATH).
# Exit: 0 the worktree is ready; 1 it exists but `npm ci` failed or couldn't run; 2 it
# wasn't created (bad arguments, a failed fetch or ls-remote, git refused).
set -uo pipefail

die() { echo "✘ kit-worktree: $*" >&2; exit 2; }
usage() { echo "usage: kit-worktree.sh <dir> <branch> [<start>] | <dir> --detach <commit>" >&2; exit 2; }

[ $# -ge 2 ] && [ $# -le 3 ] || usage
dir=$1 detach=0 branch="" start=""
if [ "$2" = --detach ]; then
	[ $# -eq 3 ] || usage
	detach=1; start=$3
else
	branch=$2; start=${3:-}
fi
case "$dir" in -*) usage ;; esac
case "$branch$start" in -*) usage ;; esac
case "$dir" in /*) ;; *) die "<dir> must be an absolute path (the scratchpad, or a mktemp -d): $dir" ;; esac
while [ "${dir%/}" != "$dir" ]; do dir=${dir%/}; done   # the npm log goes beside the worktree, not into it
[ -n "$dir" ] || usage
if [ -e "$dir" ]; then
	[ -d "$dir" ] || die "$dir exists and isn't a directory"
	[ -z "$(ls -A "$dir" 2>/dev/null)" ] || die "$dir exists and isn't empty: name a new directory"
fi

root=$(cd "$(dirname "$0")/.." && pwd)
# A hook or another worktree's environment must not choose the repo for us.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
git -C "$root" rev-parse --git-dir >/dev/null 2>&1 || die "$root isn't a git checkout"
git -C "$root" fetch -q origin 2>/dev/null || die "git fetch origin failed: a worktree cut now could start from a stale base. Fix the fetch, then run this again"

exists=0 remote_only=0
if [ "$detach" -eq 0 ]; then
	git -C "$root" check-ref-format --branch "$branch" >/dev/null 2>&1 || die "'$branch' isn't a valid branch name"
	if git -C "$root" rev-parse -q --verify "refs/heads/$branch" >/dev/null; then
		exists=1
		[ -z "$start" ] || die "the branch $branch already exists, so <start> ($start) wouldn't be used: leave it out to check the branch out as it is"
	elif git -C "$root" rev-parse -q --verify "refs/remotes/origin/$branch" >/dev/null; then
		# A branch of that name cut from the base would lack origin's commits, and its
		# push would be refused, or forced over them. origin is asked, not only the
		# tracking ref: the fetch above doesn't prune, and a branch origin has deleted
		# would start the work from its old commit. The full ref name, because
		# ls-remote matches a pattern's last parts: `--heads origin fixes` also
		# finds refs/heads/team/fixes. Exit 2 means no such ref; any other failure
		# (the network, a login) says nothing either way, so it stops here.
		git -C "$root" ls-remote --exit-code origin "refs/heads/$branch" >/dev/null 2>&1; lsr=$?
		case $lsr in
			0) remote_only=1 ;;
			2) ;;
			*) die "git ls-remote origin failed (exit $lsr), so whether origin still has $branch is unknown: fix that, then run this again" ;;
		esac
		if [ "$remote_only" -eq 1 ]; then
			[ -z "$start" ] || die "origin has a branch $branch, so <start> ($start) wouldn't be used: leave it out to work on origin's"
			start=origin/$branch
		fi
	fi
fi
if [ "$exists" -eq 0 ] && [ -z "$start" ]; then
	start=$(git -C "$root" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) || start=origin/main
fi
if [ "$exists" -eq 0 ]; then
	git -C "$root" rev-parse -q --verify "$start^{commit}" >/dev/null || die "no commit named $start in this clone"
fi

if [ "$detach" -eq 1 ]; then
	git -C "$root" worktree add -q --detach "$dir" "$start" || die "git worktree add failed (above)"
	echo "✔ worktree: $dir, detached at $(git -C "$dir" rev-parse --short HEAD) ($start)"
elif [ "$exists" -eq 1 ]; then
	git -C "$root" worktree add -q "$dir" "$branch" || die "git worktree add failed (above): is $branch checked out in another worktree?"
	echo "✔ worktree: $dir, on the existing branch $branch ($(git -C "$dir" rev-parse --short HEAD))"
elif [ "$remote_only" -eq 1 ]; then
	git -C "$root" worktree add -q --track -b "$branch" "$dir" "$start" || die "git worktree add failed (above)"
	echo "✔ worktree: $dir, on $branch, a new local branch at $start, which it tracks ($(git -C "$dir" rev-parse --short HEAD))"
else
	git -C "$root" worktree add -q --no-track -b "$branch" "$dir" "$start" || die "git worktree add failed (above)"
	echo "✔ worktree: $dir, on the new branch $branch, cut from $start ($(git -C "$dir" rev-parse --short HEAD))"
fi

rc=0
npm_bin=${KIT_WORKTREE_NPM:-npm}
if [ ! -f "$dir/package-lock.json" ]; then
	echo "ℹ no package-lock.json at that commit: npm ci skipped"
elif ! command -v "$npm_bin" >/dev/null; then
	echo "✘ kit-worktree: no $npm_bin to run npm ci with: the worktree is there, without the pinned CLI" >&2; rc=1
elif (cd "$dir" && "$npm_bin" ci --no-audit --no-fund) >"$dir.npm.log" 2>&1 </dev/null; then
	rm -f "$dir.npm.log"
	echo "✔ npm ci: the pinned CLI is installed there"
else
	echo "✘ kit-worktree: npm ci failed (log: $dir.npm.log): the worktree is there, without the pinned CLI" >&2; rc=1
fi
echo "  The harvest scripts (scan, cleanup, sync) still run from the main clone."
echo "  When you're done: git worktree remove $dir"
exit $rc
