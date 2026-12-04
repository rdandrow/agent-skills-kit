#!/usr/bin/env bash
# A short, read-only status of the harvest loop, for the start of a session in this
# repo (plan step 5.1; .claude/settings.json runs it as a SessionStart hook).
#
#   scripts/kit-status.sh          # a few lines of text
#   scripts/kit-status.sh --hook   # the same, as SessionStart hook JSON
#
# It reports, from local data only (no fetch, no catalog refresh, so it stays fast):
#   - per source repo, the commits to its agent files (local skills, profile,
#     CLAUDE.md) since the last harvest's saved branch tips, on the refs as of its
#     last fetch
#   - the deferred ideas in .harvest-ideas that met their bar at the last scan
#     (harvest-scan.sh records them in .harvest-state/ideas.status)
#   - kit plugin installs behind the cached catalog, per check-installs.sh --offline,
#     with the catalog's age (the next scripts/sync-installs.sh refreshes it)
# Each line says what to run for the full picture.
#
# It always exits 0 and prints nothing when there's nothing to report on: no
# .harvest-sources (a fresh clone, CI, another machine). A source it can't read gets
# a short note, never an error that would stop a session from starting.
#
# Files can be moved for tests: HARVEST_SOURCES, HARVEST_STATE_DIR, HARVEST_IDEAS;
# Claude Code's own CLAUDE_CONFIG_DIR.
set -uo pipefail

hook=0
[ "${1:-}" != --hook ] || hook=1
kit=$(cd "$(dirname "$0")/.." && pwd)
sources=${HARVEST_SOURCES:-$kit/.harvest-sources}
state_dir=${HARVEST_STATE_DIR:-$kit/.harvest-state}
ideas=${HARVEST_IDEAS:-$kit/.harvest-ideas}
check=$kit/plugins/kit-dev/skills/project-profile/check-installs.sh
[ -f "$sources" ] || exit 0
# shellcheck source=scripts/lib/repo.sh
. "$kit/scripts/lib/repo.sh"

lines=()
changed="" quiet=0 unread=""
behind=0 missing=0 behind_repos=""
while read -r src _; do
	case "$src" in '' | '#'*) continue ;; esac
	src=${src/#\~/$HOME}
	name=$(basename "$src")
	if ! git -C "$src" rev-parse --git-dir >/dev/null 2>&1; then
		unread="$unread $name"; continue
	fi
	tips_file=$state_dir/$(state_id "$src").tips
	if [ -s "$tips_file" ]; then
		tips=()
		while IFS= read -r t; do git -C "$src" cat-file -e "$t^{commit}" 2>/dev/null && tips+=("$t"); done <"$tips_file"
		n=$(git -C "$src" rev-list --count --branches --remotes ${tips[@]+--not "${tips[@]}"} \
			-- .claude/skills .claude/project-profile.md CLAUDE.md 2>/dev/null || echo "?")
	else
		n="never harvested"
	fi
	case "$n" in
		0) quiet=$((quiet + 1)) ;;
		"never harvested") changed="$changed, $name (never harvested)" ;;
		*) changed="$changed, $name ($n)" ;;
	esac
	if command -v python3 >/dev/null; then
		root=$(git -C "$src" rev-parse --show-toplevel 2>/dev/null)
		rows=$( (cd "$root" && "$check" --offline --tsv) 2>/dev/null || true)
		b=$(printf '%s\n' "$rows" | awk -F '\t' '$4 == "BEHIND"' | grep -c . || true)
		m=$(printf '%s\n' "$rows" | awk -F '\t' '$4 == "MISSING"' | grep -c . || true)
		behind=$((behind + b)) missing=$((missing + m))
		[ $((b + m)) -eq 0 ] || behind_repos="$behind_repos $name"
	fi
done <"$sources"

if [ -n "$changed" ]; then
	lines+=("Agent-file commits since the last harvest:${changed#,}$([ $quiet -eq 0 ] || echo "; $quiet repo(s) with none"). Details: scripts/harvest-scan.sh")
else
	lines+=("No agent-file commits in any source repo since the last harvest.")
fi

if [ -f "$ideas" ]; then
	total=$(grep -c '^\[.*\][[:space:]]*$' "$ideas" || true)
	status_file=$state_dir/ideas.status
	if [ -f "$status_file" ]; then
		when=$(sed -n 's/^scanned //p' "$status_file" | head -1)
		met=$(sed -n 's/^met //p' "$status_file" | tr '\n' ' ' | sed 's/ $//')
		if [ -n "$met" ]; then
			lines+=("Deferred ideas that met their bar at the last scan ($when): $met. Propose them (harvest skill).")
		else
			lines+=("Deferred ideas: none of $total met its bar at the last scan ($when).")
		fi
	else
		lines+=("Deferred ideas: $total, not checked yet (scripts/harvest-scan.sh checks them).")
	fi
fi

if command -v python3 >/dev/null; then
	known=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/known_marketplaces.json
	cached=$(jq -r '."agent-skills-kit".lastUpdated // empty' "$known" 2>/dev/null | cut -c1-10)
	if [ $((behind + missing)) -gt 0 ]; then
		lines+=("Kit installs: $behind behind, $missing missing, in$behind_repos (catalog as of ${cached:-unknown}). Update: scripts/sync-installs.sh (the user's call)")
	else
		lines+=("Kit installs: current in every source repo (catalog as of ${cached:-unknown}).")
	fi
fi
[ -z "$unread" ] || lines+=("Not readable as git repos:$unread (check .harvest-sources).")

text=$(printf 'Kit harvest status (local data only):\n'; printf -- '- %s\n' "${lines[@]}")
if [ $hook -eq 1 ]; then
	command -v jq >/dev/null || { printf '%s\n' "$text"; exit 0; }
	jq -n --arg t "$text" '{systemMessage: $t, hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $t}}'
else
	printf '%s\n' "$text"
fi
exit 0
