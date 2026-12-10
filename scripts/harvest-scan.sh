#!/usr/bin/env bash
# List what changed in each consuming repo's agent files since the last harvest.
#
#   scripts/harvest-scan.sh                  # scan everything not yet harvested
#   scripts/harvest-scan.sh --since <date>   # commits since <date>, not since the last harvest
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
# later. When an earlier scan's record is still pending (no --mark-harvested since:
# a scan again during a harvest, --since or not), each source's block ends with what
# landed since the first such scan, kept in <repo>.unmarked until the mark: the
# commits to agent files and the candidate lines new, changed, duplicated, or
# malformed since, under "NEW SINCE THE FIRST SCAN NOT YET MARKED" (or it says there
# are none), since the mark will count them as reviewed. For every changed agent file (local skills, project profile, Kit candidates
# file, CLAUDE.md), across
# all local and remote branches, it prints:
#   - the newest commit
#   - the version the last harvest saw (diff from that)
#   - whether the default branch has the change yet
# It also lists uncommitted edits and stashes, which it reports but doesn't scan.
#
# When the Kit candidates changed, it also lists the lines that are new or changed
# (scripts/kit-candidates.sh diff), from every branch with new commits to them, each
# compared with every version the last harvest saw. A line found only on unmerged
# branches names them; one new ID used by different lines on two branches is a DUP-ID.
#
# Candidates live in .claude/kit-candidates.md. They used to be a section of the
# profile, and a repo that hasn't moved them is still read: both places count as one
# list (an ID used in both is a DUP-ID), and the source is flagged for as long as its
# default branch's profile has the section.
#
# Local skills. For each source's default branch, every skill under .claude/skills/
# (a directory with a SKILL.md) is one of:
#   - a duplicate: it has the name of a skill in a kit plugin the repo enables (its
#     .claude/settings.json on that branch). Both load there, so it's flagged until
#     the local one is gone (or renamed)
#   - taken: a covered candidate line names it by path (.claude/skills/<name>/), so
#     the kit holds it now, under whatever name. Flagged until it's gone, or until
#     the list below has it as "trimmed:" with that line's ID (the repo kept one with
#     only its own facts). An entry that doesn't name the ID may be older than the take,
#     so it doesn't settle it
#   - decided: a candidate line in another status names it by path, or it's on that
#     source's list of decided local skills, .harvest-state/<repo id>.local-skills,
#     which the harvest writes: one skill name per line, the decision after it
#     (project-only: <why>, trimmed: KC-<n> <why>, proposed: <idea>), # starts a comment
#   - undecided: none of those. Flagged, so that a local skill can't sit unseen: the
#     harvest sorts it, then lists it with its decision
# A name on the list that the repo no longer has is noted, for the line to be removed.
#
# Deferred ideas: the gitignored .harvest-ideas file holds kit changes that are waiting
# on something (a candidate line's [deferred] status means the same: a condition the
# harvest named; a repo-count bar is optional, extra evidence), one block each:
#   [<name>]
#   change: <the kit change it would make>
#   repos: <repos that have shown it so far: their folder names, as in .harvest-sources,
#           separated by spaces or commas>
#   waiting-on: <what it's waiting for: a decision, a prototype, usage data>
#   review-by: <YYYY-MM-DD: the date to decide it by>
#   bar: <how many repos must show it, e.g. 2>
#   match: <a grep -E pattern, case-insensitive, for candidate lines that show it>
# Every idea needs a review-by: or a bar: (or both), so that something brings it back;
# the other keys are optional here (the harvest skill asks for more: waiting-on: and
# review-by: on every idea it defers). A note after " #" on a repos:, bar:, or
# review-by: line is dropped; on the other keys a # is part of the value (a pattern
# may hold one), so keep longer notes on their own # lines. Lines starting with # are comments. After the sources,
# the scan prints:
#   - each idea due for review: its review-by: date is today or earlier
#   - each idea whose evidence meets its bar: the repos listed, plus every other source
#     whose default branch has an open, deferred, or older-format candidate line
#     matching "<target> <lesson>"
#   - for an idea with a match: and no bar:, the sources that match and aren't in its
#     repos: line yet (more evidence to record, not a trigger)
# Flagged: an idea with neither date nor bar, a date that isn't YYYY-MM-DD, a bar that
# isn't a whole number, and a pattern grep rejects. A bad bar or pattern is never
# counted as met, but the idea's review date, if it has a valid one, still applies.
#
# It records which ideas met their bar, and how many have one, in
# .harvest-state/ideas.status, for scripts/kit-status.sh. Review dates aren't cached:
# kit-status.sh reads them from .harvest-ideas itself, so an idea added, re-dated, or
# deleted after the scan is right at the next session start.
#
# Files can be moved for tests: HARVEST_SOURCES, HARVEST_STATE_DIR, HARVEST_IDEAS; and
# the day review dates are compared with: HARVEST_TODAY (YYYY-MM-DD; the scan says so
# when it's set).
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
date_re='^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$'   # kit-status.sh has a copy
candidates=$PWD/scripts/kit-candidates.sh
[ -f "$sources_file" ] || { echo "no $sources_file file (see .claude/skills/harvest/SKILL.md)" >&2; exit 1; }
mkdir -p "$state_dir"
work=$(mktemp -d "${TMPDIR:-/tmp}/harvest-scan.XXXXXX") || exit 1
trap 'rm -rf "$work"' EXIT
: >"$work/current.tsv"   # every source's current candidate lines, for the ideas check

# state_id, default_branch, valid_tips, profile_has_candidates, AGENT_PATHS,
# PROFILE_PATH, CANDIDATES_PATH: shared (scripts/lib/repo.sh).
# shellcheck source=scripts/lib/repo.sh
. scripts/lib/repo.sh
PATHS=("${AGENT_PATHS[@]}")   # from scripts/lib/repo.sh, shared with kit-status.sh



# show_parsed <rev>: that revision's Kit candidates, parsed: the candidates file's,
# then the ones in a profile that still has the old section. Nothing for a file that
# doesn't exist there (deleted, renamed, or not yet created).
show_parsed() {
	if git -C "$src" cat-file -e "$1:$CANDIDATES_PATH" 2>/dev/null; then
		git -C "$src" show "$1:$CANDIDATES_PATH" 2>/dev/null | "$candidates" parse --file || true
	fi
	if git -C "$src" cat-file -e "$1:$PROFILE_PATH" 2>/dev/null; then
		git -C "$src" show "$1:$PROFILE_PATH" 2>/dev/null | "$candidates" parse || true
	fi
}

# candidates_report: the Kit candidates lines to read, from every branch with new
# commits to the candidates file or the profile. Every branch is compared with the
# union of the versions the last harvest saw (both files at each saved tip, or on every
# branch before the --since date), so a line harvested on one branch doesn't come back
# after a merge, squash, or rebase, a branch that lacks another's lines can't make them
# look new, and a line moved from the profile to the file is the same line. Rows found
# on several branches are listed once, with the branches named.
candidates_report() {
	local ref name tip seen_tips=" " b default_tip=""
	[ -z "$default" ] || default_tip=$(git -C "$src" rev-parse -q --verify "$default^{commit}" 2>/dev/null || true)
	local -a homes=("$CANDIDATES_PATH" "$PROFILE_PATH")
	: >"$work/rows.tsv"
	: >"$work/old.tsv"
	case $base_mode in
		tips) for b in "${old_tips[@]}"; do show_parsed "$b" >>"$work/old.tsv"; done ;;
		until)
			while IFS= read -r b; do
				b=$(git -C "$src" log -1 --format=%H "$b" "${base_for[@]}" -- "${homes[@]}" 2>/dev/null || true)
				[ -z "$b" ] || show_parsed "$b" >>"$work/old.tsv"
			done < <(git -C "$src" for-each-ref --format='%(refname)' refs/heads refs/remotes | grep -v '^refs/remotes/[^/]*/HEAD$') ;;
	esac
	# Full ref names, so a remote's HEAD symref can be told apart and skipped.
	while IFS= read -r ref; do
		[ -n "$ref" ] || continue
		tip=$(git -C "$src" rev-parse -q --verify "$ref^{commit}" 2>/dev/null) || continue
		case "$seen_tips" in *" $tip "*) continue ;; esac
		seen_tips="$seen_tips$tip "
		# A branch the default branch already contains has nothing of its own: its file is
		# an older version of the default one. A local default branch that is behind its
		# remote is the common case, and its stale lines (a duplicate ID since fixed) were
		# once reported as the default branch's.
		if [ -n "$default_tip" ] && [ "$tip" != "$default_tip" ] \
			&& git -C "$src" merge-base --is-ancestor "$tip" "$default_tip" 2>/dev/null; then
			continue
		fi
		# Only branches with new commits to either file.
		[ -n "$(git -C "$src" rev-list -1 "$ref" ${range[@]+"${range[@]}"} -- "${homes[@]}" 2>/dev/null)" ] || continue
		name=${ref#refs/heads/}; name=${name#refs/remotes/}
		show_parsed "$tip" >"$work/new.tsv"
		"$candidates" diff "$work/old.tsv" "$work/new.tsv" | awk -v r="$name" '{ print $0 "\t" r }' >>"$work/rows.tsv"
	done < <(git -C "$src" for-each-ref --format='%(refname)' refs/heads refs/remotes | grep -v '^refs/remotes/[^/]*/HEAD$')
	[ -s "$work/rows.tsv" ] || return 0
	awk -F '\t' -v def="${default#origin/}" '
	{
		k = $1 "\t" $2 "\t" $3 "\t" $4 "\t" $5 "\t" $6
		if (!(k in refs)) { order[++n] = k; refs[k] = "" }
		r = $7; sub(/^origin\//, "", r)
		if (index(" " refs[k] " ", " " r " ") == 0) refs[k] = refs[k] (refs[k] == "" ? "" : " ") r
	}
	$1 == "NEW" || $1 == "CHANGED" { if ($2 != "-") { if (($2 in lesson) && lesson[$2] != $6) clash[$2] = 1; lesson[$2] = $6 } }
	END {
		for (id in clash) { order[++n] = "DUP\t" id "\t-\t-\t-\tused by different new lines on different branches"; refs[order[n]] = def }
		printf "  Kit candidates to read (%d):\n", n
		for (i = 1; i <= n; i++) {
			split(order[i], c, "\t")
			where = (refs[order[i]] == def || index(" " refs[order[i]] " ", " " def " ")) ? "" : "   [only on: " refs[order[i]] "]"
			id = (c[2] == "-") ? "(no ID)" : c[2]
			if (c[1] == "BAD") { printf "        %-8s %s%s\n", "MALFORMED", substr(c[6], 1, 110), where; continue }
			if (c[1] == "DUP") { printf "        %-8s %s: %s%s\n", "DUP-ID", id, c[6], where; continue }
			st = (c[3] == "-") ? "" : " [" c[3] "]"
			printf "        %-8s %s%s %s (%s): %s%s\n", c[1], id, st, c[4], c[5], substr(c[6], 1, 80), where
		}
	}' "$work/rows.tsv"
}

# pending_report <base file>: what landed since the first scan no --mark-harvested has
# promoted yet (its tips are kept in <repo>.unmarked until the mark): the commits to
# agent files, and the candidate lines new, changed, duplicated, or malformed since.
# --mark-harvested marks the newest scan, so these would count as reviewed without
# being read: a scan run late in a harvest picked up two candidate lines that way.
# The base is the first unmarked scan, not the one just before, so a third scan
# still lists what the second did. Branches the default branch already contains are
# skipped, as in candidates_report. (uses: src default work PATHS)
pending_report() {
	local t ref tip commits seen=" " default_tip=""
	local -a prev=() homes=("$CANDIDATES_PATH" "$PROFILE_PATH")
	while IFS= read -r t; do prev+=("$t"); done < <(valid_tips "$src" "$1")
	if [ ${#prev[@]} -eq 0 ]; then
		echo "  ⚠ the record of an earlier scan, not yet marked, names no commit this repo has: what's new since it can't be told"
		return 0
	fi
	[ -z "$default" ] || default_tip=$(git -C "$src" rev-parse -q --verify "$default^{commit}" 2>/dev/null || true)
	commits=$(git -C "$src" log --branches --remotes --not "${prev[@]}" --format='%h %s' -- "${PATHS[@]}")
	: >"$work/pending-old.tsv"
	: >"$work/pending-rows.tsv"
	: >"$work/pending-old-dups"
	for t in "${prev[@]}"; do
		show_parsed "$t" >"$work/pending-tip.tsv"
		cat "$work/pending-tip.tsv" >>"$work/pending-old.tsv"
		# The duplicates each base tip already had, as diff counts them ("<n> lines use
		# this ID"): diff reports every duplicate, as it does every malformed line. Per tip,
		# since two branches' versions of one line aren't a duplicate.
		"$candidates" diff "$work/pending-tip.tsv" "$work/pending-tip.tsv" | awk -F '\t' '$1 == "DUP" { print $2 "\t" $6 }' >>"$work/pending-old-dups"
	done
	while IFS= read -r ref; do
		tip=$(git -C "$src" rev-parse -q --verify "$ref^{commit}" 2>/dev/null) || continue
		case "$seen" in *" $tip "*) continue ;; esac
		seen="$seen$tip "
		if [ -n "$default_tip" ] && [ "$tip" != "$default_tip" ] \
			&& git -C "$src" merge-base --is-ancestor "$tip" "$default_tip" 2>/dev/null; then
			continue
		fi
		[ -n "$(git -C "$src" rev-list -1 "$ref" --not "${prev[@]}" -- "${homes[@]}" 2>/dev/null)" ] || continue
		show_parsed "$tip" >"$work/pending-new.tsv"
		# A malformed line counts only if the base didn't have it, and a duplicate's count
		# only if no base tip had that count for that ID; a line that reuses an ID ("reuses
		# an ID an earlier line had") always counts. The old rows are read in BEGIN:
		# FNR == NR misreads an empty first file.
		"$candidates" diff "$work/pending-old.tsv" "$work/pending-new.tsv" | awk -F '\t' -v old="$work/pending-old.tsv" -v dups="$work/pending-old-dups" '
			BEGIN {
				while ((getline l < old) > 0) { split(l, f, "\t"); if (f[1] == "BAD") bad[f[6]] = 1 }
				while ((getline l < dups) > 0) dup[l] = 1
			}
			$1 == "NEW" || $1 == "CHANGED" || ($1 == "DUP" && !(($2 "\t" $6) in dup)) || ($1 == "BAD" && !($6 in bad))' >>"$work/pending-rows.tsv"
	done < <(git -C "$src" for-each-ref --format='%(refname)' refs/heads refs/remotes | grep -v '^refs/remotes/[^/]*/HEAD$')
	if [ -z "$commits" ] && [ ! -s "$work/pending-rows.tsv" ]; then
		echo "  ℹ nothing new to agent files since the first scan not yet marked"
		return 0
	fi
	echo "  ⚠ NEW SINCE THE FIRST SCAN NOT YET MARKED (--mark-harvested marks this scan): read or sort these before marking"
	[ -z "$commits" ] || printf '%s\n' "$commits" | sed 's/^/      commit /'
	awk -F '\t' '!seen[$0]++ {
		id = ($2 == "-") ? "(no ID)" : $2
		if ($1 == "BAD") { printf "      %-8s %s\n", "MALFORMED", substr($6, 1, 110); next }
		if ($1 == "DUP") { printf "      %-8s %s: %s\n", "DUP-ID", id, $6; next }
		st = ($3 == "-") ? "" : " [" $3 "]"
		printf "      %-8s %s%s %s (%s): %s\n", $1, id, st, $4, $5, substr($6, 1, 80)
	}' "$work/pending-rows.tsv"
}

# The kit's own skills, as <plugin>:<name> lines: a local skill with one of these names
# is a duplicate.
kit_skills=$(for d in plugins/*/skills/*/; do [ -f "${d}SKILL.md" ] || continue; d=${d%/}; p=${d#plugins/}; echo "${p%%/*}:${d##*/}"; done)

# local_skills_report: the duplicate and undecided local skills on the default branch
# (uses: src default id state_dir kit_skills).
local_skills_report() {
	local name kit hit list=$state_dir/$id.local-skills listed="" trimmed rows enabled found=""
	[ ! -f "$list" ] || listed=$(awk '{ sub(/#.*/, "") } NF { print $1 }' "$list")
	rows=$(show_parsed "$default")
	# The kit plugins this repo enables on its default branch: a name shared with a
	# skill of a plugin it doesn't enable isn't loaded twice.
	enabled=$(git -C "$src" show "$default:.claude/settings.json" 2>/dev/null | tr -d ' \t\n' \
		| grep -oE '"kit-[a-z-]+@agent-skills-kit":true' | sed -E 's/^"([^@]+)@.*/\1/' || true)
	while IFS= read -r name; do
		[ -n "$name" ] || continue
		git -C "$src" cat-file -e "$default:.claude/skills/$name/SKILL.md" 2>/dev/null || continue
		found="$found$name"$'\n'
		kit=$(printf '%s\n' "$kit_skills" | awk -F: -v n="$name" '$2 == n { print; exit }')
		if [ -n "$kit" ] && printf '%s\n' "$enabled" | grep -qxF -- "${kit%%:*}"; then
			echo "  ⚠ local skill $name has the name of $kit, which the repo enables: both load there. It goes once the repo has the kit's (or gets another name, if it's a different thing)"
			continue
		fi
		# A candidate line that names it by path: ".claude/skills/<name>" not followed by
		# more of a name (so "auth" doesn't match ".claude/skills/auth-matrix/"). A covered
		# one means the kit took the skill; any other status is a decision that leaves it.
		trimmed=""
		[ ! -f "$list" ] || trimmed=$(awk -v n="$name" '{ sub(/#.*/, "") } $1 == n && $2 == "trimmed:" { for (i = 3; i <= NF && $i ~ /^KC-[0-9]+,?$/; i++) { sub(/,$/, "", $i); printf " %s ", $i } }' "$list")
		hit=$(printf '%s\n' "$rows" | awk -F '\t' -v n=".claude/skills/$name" -v trimmed="$trimmed" '
			function names(s,   i) {
				while ((i = index(s, n)) > 0) { if (substr(s, i + length(n), 1) !~ /[A-Za-z0-9_-]/) return 1; s = substr(s, i + 1) }
				return 0
			}
			names($5 " " $6) { if ($3 ~ /^covered/ && !index(trimmed, " " $2 " ")) { print $2 " [" $3 "]"; taken = 1; exit } other = 1 }
			END { if (!taken && other) print "decided" }')
		case "$hit" in
			decided) continue ;;
			'') ;;
			*)
				echo "  ⚠ local skill $name: the kit took it ($hit). It goes once the repo has that release, or, if the repo keeps a trimmed one, gets a \"$name trimmed: ${hit%% *} <why>\" line in $list"; continue ;;
		esac
		if printf '%s\n' "$listed" | grep -qxF -- "$name"; then continue; fi
		echo "  ● local skill $name: no harvest has decided it (no candidate line names .claude/skills/$name/, and it isn't in $list). Sort it, then list it there with the decision"
	done < <(git -C "$src" ls-tree -d --name-only "$default:.claude/skills/" 2>/dev/null || true)
	while IFS= read -r name; do
		[ -n "$name" ] || continue
		printf '%s' "$found" | grep -qxF -- "$name" || echo "  ℹ $list lists $name, which $default no longer has: remove the line"
	done <<<"$listed"
}

while read -r src since _; do
	case "$src" in '' | '#'*) continue ;; esac
	src="${src/#\~/$HOME}"
	id=$(state_id "$src")
	tips_file="$state_dir/$id.tips"
	pending_file="$state_dir/$id.pending"
	unmarked_file="$state_dir/$id.unmarked"   # the first scan since the last mark

	if [ "$mode" = mark ]; then
		if [ -f "$pending_file" ]; then
			mv "$pending_file" "$tips_file" || { echo "✘ $src: couldn't save the pending scan as reviewed" >&2; exit 1; }
			rm -f "$unmarked_file"
			echo "✔ $src: marked harvested ($(wc -l <"$tips_file" | tr -d ' ') branch tips)"
		else
			echo "⚠ $src: no pending scan to mark; run a scan first"
		fi
		continue
	fi

	if ! git -C "$src" rev-parse --git-dir >/dev/null 2>&1; then echo "################ $src"; echo "  ✘ not a git repo"; continue; fi
	git -C "$src" fetch -q --all 2>/dev/null || fetch_warn="  ⚠ fetch failed; using local refs"

	# Baseline: an explicit --since, else the tips saved by the last harvest, else the
	# date in .harvest-sources, else the whole history.
	range=() base_for=() base_mode=none label="the beginning" old_tips=()
	if [ -n "$since_override" ]; then
		range=(--since="$since_override"); base_for=(--until="$since_override"); base_mode=until; label="$since_override (--since)"
	elif [ -s "$tips_file" ]; then
		old_tips=()
		while IFS= read -r t; do old_tips+=("$t"); done < <(valid_tips "$src" "$tips_file")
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
		# Once, whichever of the two files changed: they hold one list between them.
		if printf '%s\n' "$files" | grep -xF -e "$CANDIDATES_PATH" -e "$PROFILE_PATH" >/dev/null; then candidates_report; fi
	fi
	# The ideas check reads each source's candidates on its default branch: settled
	# lines, not a branch that may still change.
	if [ -n "$default" ]; then
		if profile_has_candidates "$src" "$default"; then
			echo "  ⚠ Kit candidates are still in the profile on $default: they belong in $CANDIDATES_PATH now (scripts/harvest-cleanup.sh writes the move as a patch; apply it once the repo's kit-dev is 1.0.0 or later)"
		fi
		show_parsed "$default" \
			| awk -F '\t' -v OFS='\t' -v key="$id" -v name="$(basename "$src")" '{ print key, name, $0 }' >>"$work/current.tsv"
		local_skills_report
	fi

	dirty=$(git -C "$src" status --short -- "${PATHS[@]}")
	[ -z "$dirty" ] || { echo "  uncommitted (not scanned):"; echo "      ${dirty//$'\n'/$'\n'      }"; }
	stashes=$(git -C "$src" stash list | wc -l | tr -d ' ')
	[ "$stashes" = 0 ] || echo "  stashes: $stashes (not scanned; check with: git -C $src stash list)"

	# The first unmarked scan stays the base until the mark; this scan is the next pending.
	[ -s "$unmarked_file" ] || [ ! -s "$pending_file" ] || cp "$pending_file" "$unmarked_file"
	[ ! -s "$unmarked_file" ] || pending_report "$unmarked_file"
	git -C "$src" for-each-ref --format='%(objectname)' refs/heads refs/remotes | sort -u >"$pending_file"
done <"$sources_file"

[ "$mode" = mark ] && exit 0

# Deferred ideas that are due for review, or whose evidence now meets their bar.
# Patterns are matched with `grep -Ei` against "<target> <lesson>" of each source's
# open, deferred, and older-format lines (current.tsv: key, name, kind, id, status,
# date, target, lesson).
idea_check() { # uses: idea change bar repos pattern waiting review
	[ -n "$idea" ] || return 0
	total=$((total + 1))
	# Each part is checked on its own: a bad date mustn't hide a bar that's met, and a
	# bad bar or pattern mustn't hide a review that's due.
	if [ -n "$review" ] && ! [[ "$review" =~ $date_re ]]; then
		echo "  ⚠ [$idea] review-by: must be a date like 2026-12-19, not '${review}'"; review=""
		[ -n "$bar" ] || return 0
	fi
	if [ -z "$bar" ] && [ -z "$review" ]; then
		echo "  ⚠ [$idea] has neither review-by: nor bar:, so nothing would bring it back"; return 0
	fi
	if [ -n "$review" ]; then
		if ! [[ "$review" > "$today" ]]; then
			due=$((due + 1))
			echo "  ● [$idea] is due for review (review-by $review)${waiting:+: waiting on $waiting}"
			echo "      $change"
		fi
	fi
	if [ -n "$bar" ] && ! [[ "$bar" =~ ^[1-9][0-9]*$ ]]; then echo "  ⚠ [$idea] bar: must be a whole number, not '${bar}'"; return 0; fi
	[ -z "$bar" ] || barred=$((barred + 1))
	if [ -n "$pattern" ] && { printf '' | grep -Eq -- "$pattern" 2>/dev/null; [ $? -eq 2 ]; }; then
		echo "  ⚠ [$idea] match: isn't a valid extended regex: $pattern"; return 0
	fi
	local names=" " n=0 list="" fresh="" r key name text
	local -a repo_list=()
	IFS=', ' read -r -a repo_list <<<"$repos"
	for r in ${repo_list[@]+"${repo_list[@]}"}; do
		[ -n "$r" ] || continue
		case "$names" in *" $r "*) continue ;; esac
		names="$names$r "; n=$((n + 1)); list="$list $r"
	done
	# A source counts once: by its path (two sources can share a folder name), and not
	# again if its folder name is already in repos:.
	if [ -n "$pattern" ]; then
		local keys=" "
		while IFS=$'\t' read -r key name text; do
			case "$keys" in *" $key "*) continue ;; esac
			printf '%s\n' "$text" | grep -Eiq -- "$pattern" || continue
			keys="$keys$key "
			case "$names" in *" $name "*) continue ;; esac
			n=$((n + 1)); list="$list $name(new)"; fresh="$fresh $name"
		done < <(awk -F '\t' -v OFS='\t' '$3 == "OLD" || ($3 == "KC" && ($5 == "open" || $5 == "deferred")) { print $1, $2, $7 " " $8 }' "$work/current.tsv")
	fi
	if [ -n "$bar" ]; then
		if [ "$n" -ge "$bar" ]; then
			met=$((met + 1)); met_names+=("$idea")
			echo "  ✔ [$idea] meets its bar: $n of $bar repos:$list"
			echo "      $change"
		fi
	elif [ -n "$fresh" ]; then
		echo "  + [$idea] also shows in:$fresh (not in its repos: line yet)"
	fi
}
if [ -f "$ideas_file" ]; then
	echo "################ deferred ideas ($ideas_file)"
	# Only a scan compares dates, so only a scan refuses a bad HARVEST_TODAY
	# (--mark-harvested has exited above).
	today=$(date +%Y-%m-%d)
	if [ -n "${HARVEST_TODAY:-}" ]; then
		[[ "$HARVEST_TODAY" =~ $date_re ]] || { echo "HARVEST_TODAY must be a date like 2026-12-19, not '$HARVEST_TODAY'" >&2; exit 2; }
		today=$HARVEST_TODAY
		echo "  ℹ review dates are compared with HARVEST_TODAY=$today, not the real date"
	fi
	total=0 barred=0 met=0 due=0 met_names=() idea="" change="" bar="" repos="" pattern="" waiting="" review=""
	while IFS= read -r line || [ -n "$line" ]; do
		# Trailing spaces and a CR (a file saved with CRLF) aren't part of a line.
		line=${line%$'\r'}; line="${line%"${line##*[![:space:]]}"}"
		case "$line" in
			'' | '#'* | [[:space:]]'#'*) ;;
			'['*']') idea_check; idea=${line#[}; idea=${idea%]}; change="" bar="" repos="" pattern="" waiting="" review="" ;;
			change:*) change=${line#change:}; change=${change# } ;;
			bar:*) bar=${line#bar:}; bar=${bar%%#*}; bar=${bar// /} ;;
			repos:*) repos=${line#repos:}; repos=${repos%%#*} ;;
			match:*) pattern=${line#match:}; pattern=${pattern# } ;;
			waiting-on:*) waiting=${line#waiting-on:}; waiting=${waiting# } ;;
			review-by:*) review=${line#review-by:}; review=${review%%#*}; review=${review//[[:space:]]/} ;;
			# A header that can't be read ends the idea above it: the keys under it
			# belong to neither.
			'['*) idea_check; idea=""; echo "  ⚠ unreadable line: $line" ;;
			*) [ -z "${line//[[:space:]]/}" ] || echo "  ⚠ unreadable line: $line" ;;
		esac
	done <"$ideas_file"
	idea_check
	if [ "$barred" -gt 0 ]; then echo "  $met of $barred ideas meet their bar"; else echo "  no idea has a bar"; fi
	[ "$due" -eq 0 ] || echo "  $due of $total ideas are due for review"
	# For scripts/kit-status.sh (the session-start summary): when, and which.
	{
		echo "scanned $(date +%Y-%m-%d)"
		echo "total $total"
		echo "bars $barred"
		for n in ${met_names[@]+"${met_names[@]}"}; do echo "met $n"; done
	} >"$state_dir/ideas.status"
fi
echo "(saved this scan's branch tips as pending; run with --mark-harvested once the harvest PR is open)"
