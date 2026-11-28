#!/usr/bin/env bash
# List what changed in each consuming repo's agent files since the last harvest.
#
#   scripts/harvest-scan.sh                  # scan everything not yet harvested
#   scripts/harvest-scan.sh --since <date>   # ignore saved state; scan commits since <date>
#   scripts/harvest-scan.sh --mark-harvested # after a harvest: save the last scan as reviewed
#
# Sources come from the gitignored .harvest-sources file, one per line:
#   <path-to-repo>  [<date for the first harvest, e.g. 2026-11-28T14:03>]
# Lines starting with # are comments. With no date and no saved state, the whole history
# is scanned.
#
# What counts as "already harvested" is the set of branch tips a previous scan saw, not a
# timestamp. A scan saves the current tips to .harvest-state/<repo>.pending, and
# --mark-harvested promotes them to <repo>.tips. The next scan then shows only commits
# not reachable from those tips, which includes commits authored earlier but pushed
# later. For every changed agent file (local skills, project profile, CLAUDE.md), across
# all local and remote branches, it prints:
#   - the newest commit
#   - the version the last harvest saw (diff from that)
#   - whether the default branch has the change yet
# It also lists uncommitted edits and stashes, which it reports but doesn't scan.
#
# The source repos are read-only apart from `git fetch` (no pruning). State is written
# only under this repo's .harvest-state/.
set -euo pipefail
cd "$(dirname "$0")/.."

mode=scan since_override=
case "${1:-}" in
	--since) since_override="${2:?--since needs a date}" ;;
	--mark-harvested) mode=mark ;;
	'') ;;
	*) echo "usage: $0 [--since <date> | --mark-harvested]" >&2; exit 2 ;;
esac

[ -f .harvest-sources ] || { echo "no .harvest-sources file (see .claude/skills/harvest/SKILL.md)" >&2; exit 1; }
mkdir -p .harvest-state

PATHS=(.claude/skills .claude/project-profile.md CLAUDE.md)

state_id() { printf '%s' "$1" | sed 's#^/##; s#[^A-Za-z0-9._-]#_#g'; }

default_branch() {
	local repo=$1 d
	d=$(git -C "$repo" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
	if [ -z "$d" ]; then
		d=$(git -C "$repo" ls-remote --symref origin HEAD 2>/dev/null \
			| awk '/^ref:/ { sub("refs/heads/", "origin/", $2); print $2; exit }' || true)
	fi
	if [ -n "$d" ] && git -C "$repo" rev-parse -q --verify "$d" >/dev/null; then echo "$d"; return; fi
	for b in origin/main origin/master main master; do
		if git -C "$repo" rev-parse -q --verify "$b" >/dev/null; then echo "$b"; return; fi
	done
}

while read -r src since _; do
	case "$src" in '' | '#'*) continue ;; esac
	src="${src/#\~/$HOME}"
	id=$(state_id "$src")
	tips_file=".harvest-state/$id.tips"
	pending_file=".harvest-state/$id.pending"

	if [ "$mode" = mark ]; then
		if [ -f "$pending_file" ]; then
			mv "$pending_file" "$tips_file"; echo "✔ $src: marked harvested ($(wc -l <"$tips_file" | tr -d ' ') branch tips)"
		else
			echo "⚠ $src: no pending scan to mark; run a scan first"
		fi
		continue
	fi

	if ! git -C "$src" rev-parse --git-dir >/dev/null 2>&1; then echo "################ $src"; echo "  ✘ not a git repo"; continue; fi
	git -C "$src" fetch -q --all 2>/dev/null || fetch_warn="  ⚠ fetch failed; using local refs"

	# Baseline: an explicit --since, else the tips saved by the last harvest, else the
	# date in .harvest-sources, else the whole history.
	range=() base_for=() base_mode=none label="the beginning"
	if [ -n "$since_override" ]; then
		range=(--since="$since_override"); base_for=(--until="$since_override"); base_mode=until; label="$since_override (--since)"
	elif [ -s "$tips_file" ]; then
		old_tips=()
		while IFS= read -r t; do
			git -C "$src" cat-file -e "$t^{commit}" 2>/dev/null && old_tips+=("$t")
		done <"$tips_file"
		if [ ${#old_tips[@]} -gt 0 ]; then
			range=(--not "${old_tips[@]}"); base_for=("${old_tips[@]}"); base_mode=tips; label="last harvest (${#old_tips[@]} branch tips)"
		fi
	elif [ -n "${since:-}" ] && [ "$since" != - ]; then
		range=(--since="$since"); base_for=(--until="$since"); base_mode=until; label="$since"
	fi

	echo "################ $src (since: $label)"
	[ -z "${fetch_warn:-}" ] || { echo "$fetch_warn"; fetch_warn=; }
	default=$(default_branch "$src")
	echo "  on branch: $(git -C "$src" branch --show-current)   default: ${default:-unknown}"

	# Positive refs first, then the range (which may contain --not <tips>).
	files=$(git -C "$src" log --branches --remotes ${range[@]+"${range[@]}"} --format= --name-only -- "${PATHS[@]}" | sort -u)
	if [ -z "$files" ]; then
		echo "  no committed changes"
	else
		while IFS= read -r f; do
			[ -n "$f" ] || continue
			# Newest = the branch-tip-most commit among the NEW ones (topo order, not date:
			# a commit can be dated earlier than the last harvest yet pushed after it).
			newest=$(git -C "$src" log --branches --remotes ${range[@]+"${range[@]}"} --topo-order -1 --format='%h %cd %s' --date=format-local:'%Y-%m-%d %H:%M' -- "$f")
			sha=${newest%% *}
			# The version the last harvest saw: newest commit touching the file that is
			# reachable from the saved tips, or from any branch before the --since date.
			case $base_mode in
				tips) base=$(git -C "$src" log -1 --format=%h "${base_for[@]}" -- "$f") ;;
				until) base=$(git -C "$src" log --branches --remotes -1 --format=%h "${base_for[@]}" -- "$f") ;;
				*) base= ;;
			esac
			gone=""; [ -e "$src/$f" ] || gone=" (not in working tree)"
			merged=""
			if [ -n "$default" ] && ! git -C "$src" merge-base --is-ancestor "$sha" "$default" 2>/dev/null; then
				on=$(git -C "$src" branch -a --contains "$sha" --format='%(refname:short)' | grep -v HEAD | tr '\n' ' ' || true)
				merged="  ⚠ NOT on $default; only on: ${on:-no branch}"
			fi
			echo "  $f$gone"
			echo "      newest: $newest$merged"
			echo "      diff from: ${base:-none (new since baseline)}"
		done <<<"$files"
	fi

	dirty=$(git -C "$src" status --short -- "${PATHS[@]}")
	[ -z "$dirty" ] || { echo "  uncommitted (not scanned):"; echo "      ${dirty//$'\n'/$'\n'      }"; }
	stashes=$(git -C "$src" stash list | wc -l | tr -d ' ')
	[ "$stashes" = 0 ] || echo "  stashes: $stashes (not scanned; check with: git -C $src stash list)"

	git -C "$src" for-each-ref --format='%(objectname)' refs/heads refs/remotes | sort -u >"$pending_file"
done < .harvest-sources

[ "$mode" = mark ] || echo "(saved this scan's branch tips as pending; run with --mark-harvested once the harvest PR is open)"
