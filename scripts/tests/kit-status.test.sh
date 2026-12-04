#!/usr/bin/env bash
# Cases for scripts/kit-status.sh (the session-start summary), against throwaway
# source repos, a fake Claude config directory, and moved state and ideas files.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
status=$KIT/scripts/kit-status.sh
# shellcheck source=scripts/lib/repo.sh
. "$KIT/scripts/lib/repo.sh"

cfg=$T/config
catalog=$cfg/plugins/marketplaces/agent-skills-kit
export CLAUDE_CONFIG_DIR=$cfg HOME=$T/home HARVEST_SOURCES=$T/sources HARVEST_STATE_DIR=$T/state HARVEST_IDEAS=$T/ideas
mkdir -p "$HOME" "$HARVEST_STATE_DIR" "$catalog/plugins/kit-dev/.claude-plugin"
printf '{"name": "kit-dev", "version": "2.0.0"}\n' >"$catalog/plugins/kit-dev/.claude-plugin/plugin.json"
cat >"$cfg/plugins/known_marketplaces.json" <<JSON
{"agent-skills-kit": {"source": {"source": "github", "repo": "o/agent-skills-kit"}, "installLocation": "$catalog", "lastUpdated": "2026-11-15T08:00:00Z"}}
JSON

new_repo() { # <name>: one commit with a profile and settings that enable kit-dev
	git init -q -b main "$T/$1"
	mkdir -p "$T/$1/.claude"
	echo '{"enabledPlugins": {"kit-dev@agent-skills-kit": true}}' >"$T/$1/.claude/settings.json"
	printf '# Profile\n' >"$T/$1/.claude/project-profile.md"
	git -C "$T/$1" add -A && git -C "$T/$1" commit -qm start
}
new_repo alpha
new_repo beta
pa=$(cd "$T/alpha" && pwd -P) pb=$(cd "$T/beta" && pwd -P)
installs() { # <alpha version> <beta version>
	jq -n --arg a "$pa" --arg b "$pb" --arg va "$1" --arg vb "$2" \
		'{version: 2, plugins: {"kit-dev@agent-skills-kit": [{scope: "project", projectPath: $a, version: $va}, {scope: "project", projectPath: $b, version: $vb}]}}' \
		>"$cfg/plugins/installed_plugins.json"
}
installs 2.0.0 2.0.0
printf '%s\n' "$T/alpha" "$T/beta" >"$HARVEST_SOURCES"
mark() { git -C "$T/$1" rev-parse HEAD >"$HARVEST_STATE_DIR/$(state_id "$T/$1").tips"; }
mark alpha; mark beta

t  "all quiet: no commits since the last harvest"   0 'No agent-file commits in any source repo since the last harvest' "$status"
t  "…installs current, with the catalog's age"      0 'Kit installs: current in every source repo \(catalog as of 2026-11-15\)' "$status"
tn "no ideas file: no ideas line"                   0 'Deferred ideas'     "$status"

echo "x" >>"$T/alpha/.claude/project-profile.md"; git -C "$T/alpha" commit -qam "a lesson"
echo "y" >"$T/alpha/CLAUDE.md"; git -C "$T/alpha" add -A; git -C "$T/alpha" commit -qm "notes"
echo "z" >"$T/alpha/README.md"; git -C "$T/alpha" add -A; git -C "$T/alpha" commit -qm "not an agent file"
t  "commits to agent files are counted per repo"    0 'Agent-file commits since the last harvest: alpha \(2\); 1 repo\(s\) with none' "$status"
rm "$HARVEST_STATE_DIR/$(state_id "$T/beta").tips"
t  "a repo never harvested says so"                 0 'beta \(never harvested\)' "$status"
mark beta

installs 1.0.0 2.0.0
t  "installs behind are counted, with the repos"    0 'Kit installs: 1 behind, 0 missing, in alpha \(catalog as of 2026-11-15\)' "$status"
t  "…and point to the sync, as the user's call"     0 "scripts/sync-installs.sh \\(the user's call\\)" "$status"
installs 2.0.0 2.0.0

printf '[one]\nchange: x\nbar: 2\nrepos:\nmatch: x\n\n[two]\nchange: y\nbar: 2\nrepos:\nmatch: y\n' >"$HARVEST_IDEAS"
t  "ideas before any scan: not checked yet"         0 'Deferred ideas: 2, not checked yet' "$status"
printf 'scanned 2026-12-01\n' >"$HARVEST_STATE_DIR/ideas.status"
t  "ideas after a scan with none met"               0 'none of 2 met its bar at the last scan \(2026-12-01\)' "$status"
printf 'scanned 2026-12-02\nmet two\n' >"$HARVEST_STATE_DIR/ideas.status"
t  "ideas that met their bar are named"             0 'met their bar at the last scan \(2026-12-02\): two\. Propose them' "$status"

hook() { "$status" --hook | jq -r '.systemMessage, .hookSpecificOutput.hookEventName, .hookSpecificOutput.additionalContext'; }
user_text() { "$status" --hook | jq -r '.systemMessage | split("\n")[0]'; }
t  "--hook: systemMessage holds the text for the user" 0 '^Kit harvest status \(local data only\):$' user_text
context() { "$status" --hook | jq -r '.hookSpecificOutput.additionalContext | split("\n")[0]'; }
t  "…and additionalContext the same for the session" 0 '^Kit harvest status \(local data only\):$' context
t  "…and the event name"                            0 '^SessionStart$'     hook

printf '%s\n' "$T/alpha" "$T/not-a-repo" >"$HARVEST_SOURCES"; mkdir -p "$T/not-a-repo"
t  "a source that isn't a repo is a note, still exit 0" 0 'Not readable as git repos: not-a-repo' "$status"
no_sources() { HARVEST_SOURCES=$T/none "$status"; }
t  "no sources file: nothing at all, exit 0"        0 '^$'                 no_sources
fast() { s=$(date +%s); "$status" >/dev/null; e=$(date +%s); [ $((e - s)) -le 3 ] && echo fast; }
t  "it stays fast (a few seconds at most here)"     0 '^fast$'             fast
# It only reads: the state directory is the same before and after a run.
read_only() { a=$(ls -lT "$HARVEST_STATE_DIR" 2>/dev/null || ls -l --time-style=full-iso "$HARVEST_STATE_DIR"); "$status" >/dev/null
	b=$(ls -lT "$HARVEST_STATE_DIR" 2>/dev/null || ls -l --time-style=full-iso "$HARVEST_STATE_DIR"); [ "$a" = "$b" ] && echo "read-only"; }
t  "it writes nothing to the state directory"       0 '^read-only$'        read_only

done_testing
