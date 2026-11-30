#!/usr/bin/env bash
# Tag every plugin version that isn't tagged on the remote yet: <plugin>--v<version>,
# an annotated tag on HEAD made by `claude plugin tag` (which also checks that
# plugin.json and the marketplace entry agree), then pushed.
#
# Usage: scripts/release-tags.sh [--dry-run] [--remote <name>]
#
# Run by CI's "Release tags" job after Kit checks passes on main. It tags only when
# HEAD is the tip of the remote's main: tags mark reviewed, merged commits, so a run
# from a feature branch (or an older main run superseded by a newer push) tags
# nothing. Safe to re-run. --dry-run shows what it would tag, from any branch.
#
# Push credentials: if TAG_PUSH_HEADER is set (an http extraheader value), it's given
# to the one `git push` call only, and removed from the environment of everything
# else, including the claude CLI.
#
# Exit: 0 done (or nothing to do), 1 a version needs attention (a tag couldn't be
# made or pushed; a version's tag exists but the plugin changed since, which means a
# version was reused; a local tag elsewhere would be pushed), 2 usage, a missing
# tool, or the remote can't be read.
set -uo pipefail

dry=0
remote=origin
while [ $# -gt 0 ]; do
	case "$1" in
		--dry-run) dry=1; shift ;;
		--remote) [ $# -ge 2 ] || { echo "usage: --remote needs a name" >&2; exit 2; }; remote=$2; shift 2 ;;
		*) echo "usage: release-tags.sh [--dry-run] [--remote <name>]" >&2; exit 2 ;;
	esac
done

push_header=${TAG_PUSH_HEADER:-}
unset TAG_PUSH_HEADER   # nothing but the push below sees it

root=$(git rev-parse --show-toplevel) || exit 2
cd "$root" || exit 2
command -v jq >/dev/null || { echo "✘ release-tags: needs jq" >&2; exit 2; }
claude_bin=$(command -v node_modules/.bin/claude || command -v claude || true)
[ -n "$claude_bin" ] || { echo "✘ release-tags: needs the claude CLI (npm ci installs the pinned one)" >&2; exit 2; }

head=$(git rev-parse HEAD) || exit 2
main_tip=$(git ls-remote "$remote" refs/heads/main 2>/dev/null | awk '{ print $1 }') \
	|| { echo "✘ release-tags: can't read $remote" >&2; exit 2; }
if [ $dry -eq 0 ] && [ "$head" != "$main_tip" ]; then
	echo "ℹ release-tags: HEAD (${head:0:12}) isn't $remote/main's tip (${main_tip:0:12}); nothing tagged here. A run on main's tip tags it."
	exit 0
fi
# Tags and the commits they point at, so reuse checks can compare trees locally.
git fetch -q --tags "$remote" 2>/dev/null || { echo "✘ release-tags: can't fetch tags from $remote" >&2; exit 2; }
remote_tags=$(git ls-remote --tags "$remote" 2>/dev/null) || { echo "✘ release-tags: can't list tags on $remote" >&2; exit 2; }

status=0
todo=0
for pj in plugins/*/.claude-plugin/plugin.json; do
	[ -f "$pj" ] || continue
	dir=${pj%/.claude-plugin/plugin.json}
	name=$(jq -r '.name // empty' "$pj" 2>/dev/null || true)
	version=$(jq -r '.version // empty' "$pj" 2>/dev/null || true)
	if [ -z "$name" ] || [ -z "$version" ]; then
		echo "✘ release-tags: can't read a name and version from $pj" >&2
		status=1; continue
	fi
	tag="$name--v$version"
	# Peeled (^{}) lines give the commit an annotated tag points at.
	at=$(awk -v r="refs/tags/$tag^{}" '$2 == r { print $1 }' <<<"$remote_tags")
	[ -n "$at" ] || at=$(awk -v r="refs/tags/$tag" '$2 == r { print $1 }' <<<"$remote_tags")
	if [ -n "$at" ]; then
		# Already released. If the plugin changed since that commit, the version was
		# reused (for example two PRs bumping to the same number).
		if ! git cat-file -e "$at^{commit}" 2>/dev/null; then
			echo "✘ release-tags: $tag points at ${at:0:12}, which isn't in this clone; fetch and retry" >&2
			status=1
		elif ! git diff --quiet "$at" "$head" -- "$dir" 2>/dev/null; then
			echo "✘ release-tags: $dir changed since $tag (${at:0:12}) but its version is still $version: bump it in a PR" >&2
			status=1
		fi
		continue
	fi
	todo=$((todo + 1))
	if [ $dry -eq 1 ]; then
		if "$claude_bin" plugin tag "$dir" --dry-run -m "$name %s" >/dev/null 2>&1; then
			echo "would tag $tag at ${head:0:12}"
		else
			echo "✘ release-tags: claude plugin tag would refuse $tag (run it with --dry-run to see why)" >&2
			status=1
		fi
		continue
	fi
	if local_at=$(git rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null); then
		if [ "$local_at" != "$head" ]; then
			echo "✘ release-tags: a local $tag already exists at ${local_at:0:12}, not HEAD; delete it (git tag -d $tag) and re-run" >&2
			status=1; continue
		fi
	elif ! "$claude_bin" plugin tag "$dir" -m "$name %s" >/dev/null; then
		echo "✘ release-tags: claude plugin tag failed for $tag" >&2
		status=1; continue
	fi
	if [ -n "$push_header" ]; then
		pushed=$(git -c "http.https://github.com/.extraheader=$push_header" push -q "$remote" "refs/tags/$tag" 2>&1; echo "rc=$?")
	else
		pushed=$(git push -q "$remote" "refs/tags/$tag" 2>&1; echo "rc=$?")
	fi
	if [ "${pushed##*rc=}" = "0" ]; then
		echo "✔ tagged $tag at ${head:0:12}"
	else
		echo "✘ release-tags: couldn't push $tag: ${pushed%rc=*}" >&2
		status=1
	fi
done
[ $todo -gt 0 ] || [ $status -ne 0 ] || echo "✔ every plugin version is already tagged on $remote"
exit $status
