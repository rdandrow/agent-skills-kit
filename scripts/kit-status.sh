#!/usr/bin/env bash
# A short, read-only status of the harvest loop, for the start of a session in this
# repo (plan step 5.1; .claude/settings.json runs it as a SessionStart hook).
#
#   scripts/kit-status.sh          # a few lines of text
#   scripts/kit-status.sh --hook   # SessionStart hook JSON: the text for the user
#                                  # (systemMessage), and the same without repo names
#                                  # for the session (additionalContext)
#
# It reports, from local data only (no fetch, no catalog refresh, so it stays fast):
#   - per source repo, the commits to its agent files (local skills, profile, Kit
#     candidates file, CLAUDE.md) since the last harvest, on the refs as of its last
#     fetch: since the saved branch tips, else since the date in .harvest-sources. A
#     commit count, not a count of new Kit candidates: those need the scan's
#     per-branch parse.
#   - the source repos whose default branch still keeps Kit candidates in the profile
#     (they have their own file now), until each has moved them
#   - the deferred ideas that met their bar at the last scan (harvest-scan.sh records
#     them in .harvest-state/ideas.status) and whether .harvest-ideas changed since;
#     and the ideas whose review-by: date is today or earlier, read from
#     .harvest-ideas itself, so they're right whenever the file was last edited
#   - kit plugin installs per check-installs.sh --offline: behind, missing, needing a
#     look (MAIN-ONLY, NO-CATALOG), or not checkable, against the cached catalog, with
#     its date. Never "current" for a repo it couldn't check.
# Each line says what to run for the full picture.
#
# It always exits 0. Without .harvest-sources (here, or in the main clone when this is
# a linked worktree) it prints nothing: a fresh clone, CI, another machine. A source it
# can't read gets a short note, never an error that would hold up a session.
#
# The kit is public, so the session's copy names no source repo: counts only. The
# user's copy names them.
#
# Files can be moved for tests: HARVEST_SOURCES, HARVEST_STATE_DIR, HARVEST_IDEAS;
# Claude Code's own CLAUDE_CONFIG_DIR. HARVEST_TODAY (YYYY-MM-DD) replaces the day
# review dates are compared with, and the status says so. Anything else in it is
# ignored: this script never fails a session over a bad value (the scan refuses it).
set -uo pipefail

hook=0
[ "${1:-}" != --hook ] || hook=1
kit=$(cd "$(dirname "$0")/.." && pwd)
# The gitignored local files live in the main clone; a linked worktree has none.
home=$kit
if [ ! -f "$kit/.harvest-sources" ]; then
	common=$(git -C "$kit" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
	case "$common" in */.git) home=${common%/.git} ;; esac
fi
sources=${HARVEST_SOURCES:-$home/.harvest-sources}
state_dir=${HARVEST_STATE_DIR:-$home/.harvest-state}
ideas=${HARVEST_IDEAS:-$home/.harvest-ideas}
check=$kit/plugins/kit-dev/skills/project-profile/check-installs.sh
[ -f "$sources" ] || exit 0
# shellcheck source=scripts/lib/repo.sh
. "$kit/scripts/lib/repo.sh"
have_python=0; command -v python3 >/dev/null && have_python=1

user=() session=()   # the lines for the user, and for the session (no repo names)
changed="" changed_n=0 quiet=0 unread="" unread_n=0 unmoved="" unmoved_n=0
behind=0 missing=0 look=0 unchecked="" unchecked_n=0 needs="" needs_n=0
while read -r src since _; do
	case "$src" in '' | '#'*) continue ;; esac
	src=${src/#\~/$HOME}
	name=$(basename "$src")
	if ! git -C "$src" rev-parse --git-dir >/dev/null 2>&1; then
		unread="$unread $name"; unread_n=$((unread_n + 1)); continue
	fi
	# Since the last harvest's tips, else the first-harvest date, as harvest-scan.sh.
	tips=()
	while IFS= read -r t; do tips+=("$t"); done < <(valid_tips "$src" "$state_dir/$(state_id "$src").tips")
	if [ ${#tips[@]} -gt 0 ]; then
		n=$(git -C "$src" rev-list --count --branches --remotes --not "${tips[@]}" -- "${AGENT_PATHS[@]}" 2>/dev/null || echo "?")
	elif [ -n "${since:-}" ] && [ "$since" != - ]; then
		n=$(git -C "$src" rev-list --count --branches --remotes --since="$since" -- "${AGENT_PATHS[@]}" 2>/dev/null || echo "?")
	else
		n="never harvested"
	fi
	case "$n" in
		0) quiet=$((quiet + 1)) ;;
		*) changed="$changed, $name ($n)"; changed_n=$((changed_n + 1)) ;;
	esac
	# Candidates still in the profile, on the default branch as last fetched (offline:
	# no question to the remote from a session start).
	base=$(default_branch "$src" offline)
	if [ -n "$base" ] && profile_has_candidates "$src" "$base"; then
		unmoved="$unmoved, $name"; unmoved_n=$((unmoved_n + 1))
	fi
	[ $have_python -eq 1 ] || continue
	root=$(git -C "$src" rev-parse --show-toplevel 2>/dev/null)
	if ! rows=$( (cd "$root" && "$check" --offline --tsv) 2>/dev/null) && [ -z "$rows" ]; then
		unchecked="$unchecked $name"; unchecked_n=$((unchecked_n + 1)); continue
	fi
	read -r b m l < <(printf '%s\n' "$rows" | awk -F '\t' '
		$4 == "BEHIND" { b++ } $4 == "MISSING" { m++ } $4 == "MAIN-ONLY" || $4 == "NO-CATALOG" { l++ }
		END { print b + 0, m + 0, l + 0 }')
	behind=$((behind + b)) missing=$((missing + m)) look=$((look + l))
	if [ $((b + m + l)) -gt 0 ]; then needs="$needs $name"; needs_n=$((needs_n + 1)); fi
done <"$sources"

if [ -n "$changed" ]; then
	user+=("Agent-file commits since the last harvest:${changed#,}$([ $quiet -eq 0 ] || echo "; $quiet repo(s) with none"). Details: scripts/harvest-scan.sh")
	session+=("Source repos with agent-file commits since the last harvest: $changed_n ($quiet with none). Details: scripts/harvest-scan.sh")
else
	user+=("No agent-file commits in any source repo since the last harvest.")
	session+=("${user[${#user[@]}-1]}")
fi

if [ $unmoved_n -gt 0 ]; then
	user+=("Kit candidates still in the profile:${unmoved#,}. They have their own file now: scripts/harvest-cleanup.sh writes each repo's move as a patch, to apply once that repo's kit-dev is 1.0.0 or later (the user's call)")
	session+=("Source repos with Kit candidates still in the profile: $unmoved_n. They have their own file now: scripts/harvest-cleanup.sh writes each repo's move as a patch, to apply once that repo's kit-dev is 1.0.0 or later (the user's call)")
fi

if [ -f "$ideas" ]; then
	status_file=$state_dir/ideas.status
	if [ -f "$status_file" ]; then
		when=$(sed -n 's/^scanned //p' "$status_file" | head -1)
		total=$(sed -n 's/^total //p' "$status_file" | head -1)
		met=$(sed -n 's/^met //p' "$status_file" | paste -sd ',' - | sed 's/,/, /g')
		edited=""
		[ "$ideas" -nt "$status_file" ] && edited=" .harvest-ideas changed since; scripts/harvest-scan.sh rechecks it."
		bars=$(sed -n 's/^bars //p' "$status_file" | head -1)
		if [ -n "$met" ]; then
			line="Deferred ideas that met their bar at the last scan ($when): $met. Propose them (harvest skill).$edited"
		elif [ "$bars" = 0 ]; then
			line="Deferred ideas: ${total:-?} at the last scan ($when), none with a repo-count bar.$edited"
		else
			line="Deferred ideas: none of ${bars:-${total:-?}} met its bar at the last scan ($when).$edited"
		fi
	else
		line="Deferred ideas: $(grep -c '^[[:space:]]*\[.*\][[:space:]]*$' "$ideas" || true), not checked yet (scripts/harvest-scan.sh checks them)."
	fi
	user+=("$line"); session+=("$line")
	# Review dates come from the ideas file itself, not the scan's cache: an idea added,
	# re-dated, or deleted since the last scan is right here. (The same parse as the
	# scan's: a [name] line, then its review-by: line; the last one in a block counts.)
	today=$(date +%Y-%m-%d) moved=""
	date_re='^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$'   # harvest-scan.sh's
	if [[ "${HARVEST_TODAY:-}" =~ $date_re ]]; then today=$HARVEST_TODAY; moved=" (compared with HARVEST_TODAY=$today, not the real date)"; fi
	due="" iname="" idate=""
	idea_due() { [ -z "$iname" ] || ! [[ "$idate" =~ $date_re ]] || [[ "$idate" > "$today" ]] || due="$due, $iname ($idate)"; }
	while IFS= read -r iline || [ -n "$iline" ]; do
		iline=${iline%$'\r'}; iline="${iline%"${iline##*[![:space:]]}"}"
		case "$iline" in
			'['*']') idea_due; iname=${iline#[}; iname=${iname%]}; idate="" ;;
			'['*) idea_due; iname="" idate="" ;;
			review-by:*) idate=${iline#review-by:}; idate=${idate%%#*}; idate=${idate//[[:space:]]/} ;;
		esac
	done <"$ideas"
	idea_due
	if [ -n "$due" ]; then
		line="Ideas due for review$moved: ${due#, }. Decide them (harvest skill)."
		user+=("$line"); session+=("$line")
	fi
fi

if [ $have_python -eq 1 ]; then
	known=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/known_marketplaces.json
	cached=$(jq -r '."agent-skills-kit".lastUpdated // empty' "$known" 2>/dev/null | cut -c1-10)
	age="against the cached catalog of ${cached:-unknown date}"
	if [ $((behind + missing + look)) -gt 0 ]; then
		what="$behind behind, $missing missing$([ $look -eq 0 ] || echo ", $look needing a look")"
		user+=("Kit installs ($age): $what, in$needs. Update: scripts/sync-installs.sh (the user's call)")
		session+=("Kit installs ($age): $what, in $needs_n repo(s). Update: scripts/sync-installs.sh (the user's call)")
	elif [ $unchecked_n -eq 0 ]; then
		user+=("Kit installs: current $age.")
		session+=("${user[${#user[@]}-1]}")
	fi
	if [ $unchecked_n -gt 0 ]; then
		user+=("Kit installs couldn't be checked in:$unchecked. Run check-installs.sh there.")
		session+=("Kit installs couldn't be checked in $unchecked_n repo(s).")
	fi
fi
if [ $unread_n -gt 0 ]; then
	user+=("Not readable as git repos:$unread (check .harvest-sources).")
	session+=("$unread_n source(s) not readable as git repos (check .harvest-sources).")
fi

user_text=$(printf 'Kit harvest status (local data only):\n'; printf -- '- %s\n' "${user[@]}")
session_text=$(printf 'Kit harvest status (local data only):\n'; printf -- '- %s\n' "${session[@]}")
if [ $hook -eq 1 ]; then
	command -v jq >/dev/null || exit 0
	jq -n --arg u "$user_text" --arg s "$session_text" \
		'{systemMessage: $u, hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $s}}'
else
	printf '%s\n' "$user_text"
fi
exit 0
