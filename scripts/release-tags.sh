#!/usr/bin/env bash
# Tag every plugin version that isn't tagged on the remote yet: <plugin>--v<version>,
# an annotated tag on HEAD made by `claude plugin tag` (which also checks that
# plugin.json and the marketplace entry agree), then pushed.
#
# Usage: scripts/release-tags.sh [--dry-run] [--remote <name>]
#
# Run by CI's "Release tags" job after a push to main passes Kit checks. Safe to
# re-run: versions already tagged on the remote are skipped. Locally, --dry-run shows
# what CI would tag.
#
# Exit: 0 done (or nothing to do), 1 a tag couldn't be created or pushed, 2 usage or
# a missing tool. A tag that exists on the remote at a DIFFERENT commit is left alone
# and reported as an error: versions are bumped by PRs, so it means a version was reused.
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

root=$(git rev-parse --show-toplevel) || exit 2
cd "$root" || exit 2
command -v jq >/dev/null || { echo "✘ release-tags: needs jq" >&2; exit 2; }
claude_bin=$(command -v node_modules/.bin/claude || command -v claude || true)
[ -n "$claude_bin" ] || { echo "✘ release-tags: needs the claude CLI (npm ci installs the pinned one)" >&2; exit 2; }

remote_tags=$(git ls-remote --tags "$remote" 2>/dev/null) || { echo "✘ release-tags: can't list tags on $remote" >&2; exit 1; }
head=$(git rev-parse HEAD)

status=0
created=0
for pj in plugins/*/.claude-plugin/plugin.json; do
	[ -f "$pj" ] || continue
	name=$(jq -r '.name // empty' "$pj" 2>/dev/null || true)
	version=$(jq -r '.version // empty' "$pj" 2>/dev/null || true)
	if [ -z "$name" ] || [ -z "$version" ]; then
		echo "✘ release-tags: can't read a name and version from $pj" >&2
		status=1
		continue
	fi
	tag="$name--v$version"
	# Peeled (^{}) lines give the commit an annotated tag points at.
	at=$(awk -v r="refs/tags/$tag^{}" '$2 == r { print $1 }' <<<"$remote_tags")
	[ -n "$at" ] || at=$(awk -v r="refs/tags/$tag" '$2 == r { print $1 }' <<<"$remote_tags")
	if [ -n "$at" ]; then
		if [ "$at" != "$head" ] && ! git merge-base --is-ancestor "$at" "$head" 2>/dev/null; then
			echo "✘ release-tags: $tag already exists on $remote at ${at:0:12}, outside this history: was version $version reused? Left alone." >&2
			status=1
		fi
		continue
	fi
	if [ $dry -eq 1 ]; then
		echo "would tag $tag at ${head:0:12}"
		created=$((created + 1))
		continue
	fi
	if ! git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
		"$claude_bin" plugin tag "plugins/$name" -m "$name %s" >/dev/null \
			|| { echo "✘ release-tags: claude plugin tag failed for $tag" >&2; status=1; continue; }
	fi
	if git push -q "$remote" "refs/tags/$tag"; then
		echo "✔ tagged $tag at ${head:0:12}"
		created=$((created + 1))
	else
		echo "✘ release-tags: couldn't push $tag" >&2
		status=1
	fi
done
[ $created -gt 0 ] || [ $status -ne 0 ] || echo "✔ every plugin version is already tagged on $remote"
exit $status
