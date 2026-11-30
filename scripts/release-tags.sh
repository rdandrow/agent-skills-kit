#!/usr/bin/env bash
# Find and create release tags for plugin versions that aren't tagged on the remote:
# <plugin>--v<version>, an annotated tag on HEAD made by `claude plugin tag` (which
# also checks plugin.json against the marketplace). This script never pushes and never
# needs credentials: CI pushes the tags in a separate step that has the token and runs
# only git, so the claude CLI never runs in a process that can see the token.
#
# Usage:
#   scripts/release-tags.sh --list      # print the tags that would be created; no CLI needed
#   scripts/release-tags.sh --dry-run   # --list, plus `claude plugin tag --dry-run` for each
#   scripts/release-tags.sh             # create those tags locally, print their names
#   (add --remote <name> to use a remote other than origin)
#
# Rules:
#   - Only commits on the remote's main get tagged (HEAD must be reachable from
#     main's tip): reviewed, merged work only, never a feature branch. --list and
#     --dry-run work anywhere.
#   - A version whose tag exists but whose plugin directory changed since that tag is an
#     error: the version was reused (two PRs bumping to the same number), or the tag was
#     made by hand before the final commit.
#
# Remote refs are fetched into refs/kit-remote/ (not refs/tags), so a local tag with
# the same name can't block the fetch.
#
# Exit: 0 fine (tags listed or created, or none needed), 1 a version needs attention,
# 2 usage, a missing tool, or the remote can't be read.
set -uo pipefail

mode=create
remote=origin
while [ $# -gt 0 ]; do
	case "$1" in
		--list) mode=list; shift ;;
		--dry-run) mode=dry; shift ;;
		--remote) [ $# -ge 2 ] || { echo "usage: --remote needs a name" >&2; exit 2; }; remote=$2; shift 2 ;;
		*) echo "usage: release-tags.sh [--list | --dry-run] [--remote <name>]" >&2; exit 2 ;;
	esac
done

root=$(git rev-parse --show-toplevel) || exit 2
cd "$root" || exit 2
command -v jq >/dev/null || { echo "✘ release-tags: needs jq" >&2; exit 2; }
claude_bin=""
if [ "$mode" != list ]; then
	claude_bin=$(command -v node_modules/.bin/claude || command -v claude || true)
	[ -n "$claude_bin" ] || { echo "✘ release-tags: needs the claude CLI (npm ci installs the pinned one)" >&2; exit 2; }
fi

ns=refs/kit-remote
git fetch -q --no-tags --prune "$remote" "+refs/heads/main:$ns/main" "+refs/tags/*:$ns/tags/*" 2>/dev/null \
	|| { echo "✘ release-tags: can't fetch main and tags from $remote" >&2; exit 2; }
main_tip=$(git rev-parse -q --verify "$ns/main^{commit}" 2>/dev/null) \
	|| { echo "✘ release-tags: $remote has no main branch" >&2; exit 2; }
head=$(git rev-parse HEAD) || exit 2
if [ "$mode" = create ] && ! git merge-base --is-ancestor "$head" "$main_tip" 2>/dev/null; then
	echo "✘ release-tags: HEAD (${head:0:12}) isn't on $remote/main; only merged commits are tagged" >&2
	exit 1
fi

status=0
found=0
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
	if at=$(git rev-parse -q --verify "$ns/tags/$tag^{commit}" 2>/dev/null); then
		git diff --quiet "$at" "$head" -- "$dir" 2>/dev/null
		case $? in
			0) ;;
			1) echo "✘ release-tags: $dir changed since $tag (${at:0:12}) but its version is still $version: the version was reused, or the tag was made by hand before the final commit. Bump the version in a PR." >&2
			   status=1 ;;
			*) echo "✘ release-tags: couldn't compare $dir with $tag (${at:0:12})" >&2
			   status=1 ;;
		esac
		continue
	fi
	found=$((found + 1))
	case "$mode" in
		list) echo "$tag" ;;
		dry)
			if out=$("$claude_bin" plugin tag "$dir" --dry-run -m "$name %s" 2>&1); then
				echo "would tag $tag at ${head:0:12}"
			else
				echo "✘ release-tags: claude plugin tag would refuse $tag:" >&2
				printf '%s\n' "$out" | sed 's/^/    /' >&2
				status=1
			fi ;;
		create)
			if local_at=$(git rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null); then
				if [ "$local_at" != "$head" ]; then
					echo "✘ release-tags: a local $tag already exists at ${local_at:0:12}, not HEAD; delete it (git tag -d $tag) and re-run" >&2
					status=1; continue
				fi
			elif ! out=$("$claude_bin" plugin tag "$dir" -m "$name %s" 2>&1); then
				echo "✘ release-tags: claude plugin tag failed for $tag:" >&2
				printf '%s\n' "$out" | sed 's/^/    /' >&2
				status=1; continue
			fi
			echo "$tag" ;;
	esac
done
[ $found -gt 0 ] || [ $status -ne 0 ] || echo "✔ every plugin version is already tagged on $remote" >&2
exit $status
