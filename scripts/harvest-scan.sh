#!/usr/bin/env bash
# List what changed in each consuming repo's agent files since the last harvest.
#
#   scripts/harvest-scan.sh [--since <date>]
#
# Reads the gitignored .harvest-sources file, which has one source per line:
#   <path-to-repo>  <last-harvest timestamp, e.g. 2026-11-28T14:03, or "-" for never>
# Lines starting with # are comments. --since overrides every source's timestamp.
#
# For each source it fetches all remotes, then prints every changed agent file (local
# skills, project profile, CLAUDE.md) across ALL branches. For each file it shows:
#   - the newest commit
#   - which branches contain it (flagging when the default branch doesn't)
#   - any uncommitted working-tree changes
# Read-only apart from `git fetch`.
set -euo pipefail
cd "$(dirname "$0")/.."

override=
if [ "${1:-}" = --since ]; then override="${2:?--since needs a date}"; fi

[ -f .harvest-sources ] || { echo "no .harvest-sources file (see .claude/skills/harvest/SKILL.md)" >&2; exit 1; }

PATHS=(.claude/skills .claude/project-profile.md CLAUDE.md)

while read -r src since _; do
	case "$src" in '' | '#'*) continue ;; esac
	src="${src/#\~/$HOME}"
	since="${override:-$since}"
	label=$since; [ "$since" = - ] && label="the beginning"
	echo "################ $src (since: $label)"
	if ! git -C "$src" rev-parse --git-dir >/dev/null 2>&1; then echo "  ✘ not a git repo"; continue; fi

	git -C "$src" fetch -q --all --prune 2>/dev/null || echo "  ⚠ fetch failed; using local refs"
	default=$(git -C "$src" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
	echo "  on branch: $(git -C "$src" branch --show-current)   default: ${default:-unknown}"

	since_args=()
	[ "$since" != - ] && since_args=(--since="$since")

	files=$(git -C "$src" log --all ${since_args[@]+"${since_args[@]}"} --format= --name-only -- "${PATHS[@]}" | sort -u)
	if [ -z "$files" ]; then
		echo "  no committed changes"
	else
		while IFS= read -r f; do
			[ -n "$f" ] || continue
			newest=$(git -C "$src" log --all -1 --format='%h %ad %s' --date=format:'%Y-%m-%d %H:%M' -- "$f")
			sha=${newest%% *}
			gone=""; [ -e "$src/$f" ] || gone=" (not in working tree)"
			merged=""
			if [ -n "$default" ] && ! git -C "$src" merge-base --is-ancestor "$sha" "$default" 2>/dev/null; then
				merged="  ⚠ NOT on $default; only on: $(git -C "$src" branch -a --contains "$sha" --format='%(refname:short)' | grep -v HEAD | tr '\n' ' ')"
			fi
			echo "  $f$gone"
			echo "      newest: $newest$merged"
		done <<<"$files"
	fi

	dirty=$(git -C "$src" status --short -- "${PATHS[@]}")
	[ -z "$dirty" ] || { echo "  uncommitted:"; sed 's/^/      /' <<<"$dirty"; }
done < .harvest-sources
