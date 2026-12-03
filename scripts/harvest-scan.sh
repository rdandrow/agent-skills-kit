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
# When the profile changed, it also lists its Kit candidates lines that are new or
# changed since the version the last harvest saw (scripts/kit-candidates.sh diff):
# new lines, open lines whose lesson changed, duplicate IDs, and malformed lines.
#
# Deferred ideas: the gitignored .harvest-ideas file holds ideas the kit is waiting on
# evidence for, one block each:
#   [<name>]
#   change: <the kit change it would make>
#   bar: <how many repos must show it, e.g. 2>
#   repos: <repos that have shown it so far, by folder name, space-separated>
#   match: <an extended regex, case-insensitive, for candidate lines that show it>
# After the sources, the scan prints each idea whose evidence now meets its bar: the
# repos listed, plus every source with an open, deferred, or older-format candidate
# line that matches. Lines starting with # are comments.
#
# Files can be moved for tests: HARVEST_SOURCES, HARVEST_STATE_DIR, HARVEST_IDEAS.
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

sources_file=${HARVEST_SOURCES:-.harvest-sources}
state_dir=${HARVEST_STATE_DIR:-.harvest-state}
ideas_file=${HARVEST_IDEAS:-.harvest-ideas}
candidates=$PWD/scripts/kit-candidates.sh
[ -f "$sources_file" ] || { echo "no $sources_file file (see .claude/skills/harvest/SKILL.md)" >&2; exit 1; }
mkdir -p "$state_dir"
work=$(mktemp -d "${TMPDIR:-/tmp}/harvest-scan.XXXXXX") || exit 1
trap 'rm -rf "$work"' EXIT
: >"$work/current.tsv"   # every source's current candidate lines, for the ideas check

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
	tips_file="$state_dir/$id.tips"
	pending_file="$state_dir/$id.pending"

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
			if [ "$f" = .claude/project-profile.md ]; then
				git -C "$src" show "$sha:$f" 2>/dev/null | "$candidates" parse >"$work/new.tsv"
				if [ -n "$base" ]; then git -C "$src" show "$base:$f" 2>/dev/null | "$candidates" parse >"$work/old.tsv"; else : >"$work/old.tsv"; fi
				"$candidates" diff "$work/old.tsv" "$work/new.tsv" >"$work/diff.tsv"
				if [ -s "$work/diff.tsv" ]; then
					echo "      Kit candidates to read ($(wc -l <"$work/diff.tsv" | tr -d ' ')):"
					awk -F '\t' '{
						id = ($2 == "-") ? "(no ID)" : $2
						if ($1 == "BAD") { printf "        %-8s %s\n", "MALFORMED", substr($6, 1, 110); next }
						if ($1 == "DUP") { printf "        %-8s %s: %s\n", "DUP-ID", id, $6; next }
						st = ($3 == "-") ? "" : " [" $3 "]"
						printf "        %-8s %s%s %s (%s): %s\n", $1, id, st, $4, $5, substr($6, 1, 80)
					}' "$work/diff.tsv"
				fi
				sed "s#^#$(basename "$src")\t#" "$work/new.tsv" >>"$work/current.tsv"
			fi
		done <<<"$files"
	fi
	# The ideas check needs every source's candidates, changed or not.
	if [ -n "$default" ] && ! grep -q "^$(basename "$src")	" "$work/current.tsv"; then
		git -C "$src" show "$default:.claude/project-profile.md" 2>/dev/null | "$candidates" parse \
			| sed "s#^#$(basename "$src")\t#" >>"$work/current.tsv" || true
	fi

	dirty=$(git -C "$src" status --short -- "${PATHS[@]}")
	[ -z "$dirty" ] || { echo "  uncommitted (not scanned):"; echo "      ${dirty//$'\n'/$'\n'      }"; }
	stashes=$(git -C "$src" stash list | wc -l | tr -d ' ')
	[ "$stashes" = 0 ] || echo "  stashes: $stashes (not scanned; check with: git -C $src stash list)"

	git -C "$src" for-each-ref --format='%(objectname)' refs/heads refs/remotes | sort -u >"$pending_file"
done <"$sources_file"

[ "$mode" = mark ] && exit 0

# Deferred ideas whose evidence now meets their bar.
if [ -f "$ideas_file" ]; then
	echo "################ deferred ideas ($ideas_file)"
	awk -F '\t' -v cur="$work/current.tsv" '
	BEGIN { IGNORECASE = 1 }
	function check(   n, r, seen, list, k, line, f, name) {
		if (idea == "") return
		total++
		if (bar == "" || match_re == "") { printf "  ⚠ [%s] needs both bar: and match: lines\n", idea; idea = ""; return }
		n = 0; list = ""
		split(repos, r, /[ \t,]+/)
		for (k in r) if (r[k] != "" && !(r[k] in seen)) { seen[r[k]] = 1; n++; list = list " " r[k] }
		while ((getline line < cur) > 0) {
			split(line, f, "\t")
			name = f[1]
			if (f[2] == "BAD" || (f[2] == "KC" && f[4] != "open" && f[4] != "deferred")) continue
			if (tolower(f[6] " " f[7]) ~ tolower(match_re) && !(name in seen)) { seen[name] = 1; n++; list = list " " name "(new)" }
		}
		close(cur)
		if (n >= bar + 0) { met++; printf "  ✔ [%s] meets its bar: %d of %d repos:%s\n      %s\n", idea, n, bar, list, change }
		idea = ""
	}
	/^[ \t]*#/ || /^[ \t]*$/ { next }
	/^\[.*\][ \t]*$/ { check(); idea = $0; gsub(/^\[|\][ \t]*$/, "", idea); bar = ""; repos = ""; match_re = ""; change = ""; next }
	/^change:/ { change = $0; sub(/^change:[ \t]*/, "", change); next }
	/^bar:/ { bar = $0; sub(/^bar:[ \t]*/, "", bar); next }
	/^repos:/ { repos = $0; sub(/^repos:[ \t]*/, "", repos); next }
	/^match:/ { match_re = $0; sub(/^match:[ \t]*/, "", match_re); next }
	{ printf "  ⚠ unreadable line: %s\n", $0 }
	END { check(); printf "  %d of %d ideas meet their bar\n", met + 0, total + 0 }
	' "$ideas_file"
fi
echo "(saved this scan's branch tips as pending; run with --mark-harvested once the harvest PR is open)"
