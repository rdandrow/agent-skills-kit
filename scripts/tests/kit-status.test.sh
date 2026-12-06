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
t  "…installs current, against the cached catalog"  0 'Kit installs: current against the cached catalog of 2026-11-15' "$status"
tn "no ideas file: no ideas line"                   0 'Deferred ideas'     "$status"
tn "no profile with a Kit candidates section: no line about moving" 0 'still in the profile' "$status"

echo "x" >>"$T/alpha/.claude/project-profile.md"; git -C "$T/alpha" commit -qam "a lesson"
echo "y" >"$T/alpha/CLAUDE.md"; git -C "$T/alpha" add -A; git -C "$T/alpha" commit -qm "notes"
echo "z" >"$T/alpha/README.md"; git -C "$T/alpha" add -A; git -C "$T/alpha" commit -qm "not an agent file"
t  "commits to agent files are counted per repo"    0 'Agent-file commits since the last harvest: alpha \(2\); 1 repo\(s\) with none' "$status"
rm "$HARVEST_STATE_DIR/$(state_id "$T/beta").tips"
t  "a repo never harvested says so"                 0 'beta \(never harvested\)' "$status"
mark beta

installs 1.0.0 2.0.0
t  "installs behind are counted, with the repos"    0 'Kit installs \(against the cached catalog of 2026-11-15\): 1 behind, 0 missing, in alpha\.' "$status"
t  "…and point to the sync, as the user's call"     0 "scripts/sync-installs.sh \\(the user's call\\)" "$status"
installs 2.0.0 2.0.0

printf '[one]\nchange: x\nbar: 2\nrepos:\nmatch: x\n\n[two]\nchange: y\nbar: 2\nrepos:\nmatch: y\n' >"$HARVEST_IDEAS"
t  "ideas before any scan: not checked yet"         0 'Deferred ideas: 2, not checked yet' "$status"
printf 'scanned 2026-12-01\ntotal 2\n' >"$HARVEST_STATE_DIR/ideas.status"; touch -t 202612010000 "$HARVEST_IDEAS"
t  "ideas after a scan with none met"               0 'none of 2 met its bar at the last scan \(2026-12-01\)' "$status"
printf 'scanned 2026-12-02\ntotal 2\nmet two words\nmet one\n' >"$HARVEST_STATE_DIR/ideas.status"; touch -t 202612010000 "$HARVEST_IDEAS"
t  "ideas that met their bar are named, spaces and all" 0 'met their bar at the last scan \(2026-12-02\): two words, one\. Propose them' "$status"
tn "…an unchanged ideas file isn't flagged"          0 'changed since'      "$status"
touch -t 202612020000 "$HARVEST_STATE_DIR/ideas.status"; touch "$HARVEST_IDEAS"   # edited after the scan
t  "an ideas file edited since the scan is flagged" 0 '\.harvest-ideas changed since; scripts/harvest-scan\.sh rechecks it' "$status"
# Review dates are read from the ideas file itself, never from the scan's cache.
two_bars='[one]\nchange: x\nbar: 2\nrepos:\nmatch: x\n\n[two]\nchange: y\nbar: 2\nrepos:\nmatch: y\n'
printf 'scanned 2026-12-02\ntotal 5\nbars 2\n' >"$HARVEST_STATE_DIR/ideas.status"
printf '%b' "$two_bars"'\n[first idea]\nchange: a\nwaiting-on: a decision\nreview-by: 2026-12-10\n\n[second]  \nchange: b\nreview-by: 2026-12-19\r\n\n[later]\nchange: c\nreview-by: 2027-01-01\n' >"$HARVEST_IDEAS"
touch -t 202612010000 "$HARVEST_IDEAS"
status_on() { HARVEST_TODAY=$1 "$status"; }
t  "ideas due for review are named with their dates" 0 'real date\): first idea \(2026-12-10\), second \(2026-12-19\)\. Decide them' status_on 2026-12-19
t  "…and the status says the date was overridden"   0 'due for review \(compared with HARVEST_TODAY=2026-12-19, not the real date\): first idea' status_on 2026-12-19
tn "a date outside the calendar is ignored, as the scan refuses it" 0 'HARVEST_TODAY' status_on 2026-13-45
tn "…not the ones still ahead"                      0 'later'                    status_on 2026-12-19
t  "…the day before, only the earlier one"          0 'real date\): first idea \(2026-12-10\)\. Decide' status_on 2026-12-18
tn "none due: no review line"                       0 'due for review'           status_on 2026-12-01
t  "the bar line counts only ideas that have a bar" 0 'none of 2 met its bar'    status_on 2026-12-01
session_text() { HARVEST_TODAY=2026-12-19 "$status" --hook | jq -r '.hookSpecificOutput.additionalContext'; }
t  "the session's copy carries the review line too" 0 'Ideas due for review.*: first idea' session_text
# Edited after the scan: the dates still come from the file as it is now.
printf '%b' "$two_bars"'\n[second]\nchange: b\nreview-by: 2026-12-19\n\n[added since]\nchange: d\nreview-by: 2026-12-15\n\n[typo]\nchange: e\nreview-by: 12/19/2026\n\n[twice]\nchange: f\nreview-by: 2026-12-01\nreview-by: 2027-06-01\n' >"$HARVEST_IDEAS"
t  "an idea added since the last scan is listed"    0 'second \(2026-12-19\), added since \(2026-12-15\)' status_on 2026-12-19
cp "$HARVEST_IDEAS" "$T/ideas.keep"
printf '\n[noted]\nchange: x\nreview-by: 2026-12-18 # the user said yes\n' >>"$HARVEST_IDEAS"
t  "a note after # on review-by: isn't part of the date" 0 'noted \(2026-12-18\)' status_on 2026-12-19
cp "$T/ideas.keep" "$HARVEST_IDEAS"
tn "…an idea deleted since isn't"                   0 'first idea'               status_on 2026-12-19
tn "…a date that isn't a date is left to the scan to flag" 0 'typo'              status_on 2026-12-19
tn "…the last review-by: in a block is the one that counts" 0 'twice'            status_on 2026-12-19
printf '[long ago]\nchange: x\nreview-by: 2020-01-01\n' >"$HARVEST_IDEAS"
t  "a HARVEST_TODAY that isn't a date (and sorts before every date) is ignored" 0 'Ideas due for review: long ago \(2020-01-01\)' status_on 1st-of-May
t  "before any scan, a due idea is still listed"    0 'Ideas due for review: long ago' "$status"
printf 'scanned 2026-12-02\ntotal 1\nbars 0\n' >"$HARVEST_STATE_DIR/ideas.status"; touch -t 202612010000 "$HARVEST_IDEAS"
t  "no idea has a bar: the line says so"            0 'Deferred ideas: 1 at the last scan \(2026-12-02\), none with a repo-count bar' "$status"
printf '%b' "$two_bars" >"$HARVEST_IDEAS"
printf 'scanned 2026-12-02\ntotal 2\n' >"$HARVEST_STATE_DIR/ideas.status"; touch -t 202612010000 "$HARVEST_IDEAS"

hook() { "$status" --hook | jq -r '.systemMessage, .hookSpecificOutput.hookEventName, .hookSpecificOutput.additionalContext'; }
user_text() { "$status" --hook | jq -r '.systemMessage | split("\n")[0]'; }
t  "--hook: systemMessage holds the text for the user" 0 '^Kit harvest status \(local data only\):$' user_text
context() { "$status" --hook | jq -r '.hookSpecificOutput.additionalContext | split("\n")[0]'; }
t  "…and additionalContext the same for the session" 0 '^Kit harvest status \(local data only\):$' context
t  "…and the event name"                            0 '^SessionStart$'     hook
# The kit is public: the session's copy names no source repo.
installs 1.0.0 2.0.0
echo "w" >>"$T/alpha/.claude/project-profile.md"; git -C "$T/alpha" commit -qam "another"
session_copy() { "$status" --hook | jq -r '.hookSpecificOutput.additionalContext'; }
users_copy() { "$status" --hook | jq -r '.systemMessage'; }
t  "the user's copy names the repos"                0 'alpha'              users_copy
tn "the session's copy names none"                  0 'alpha|beta'         session_copy
t  "…it gives counts instead"                       0 'Source repos with agent-file commits since the last harvest: 1 \(1 with none\).*in 1 repo\(s\)' sh -c "'$status' --hook | jq -r '.hookSpecificOutput.additionalContext' | tr '\n' ' '"
installs 2.0.0 2.0.0; mark alpha

# Installs it can't check, or that need a person, are never "current".
cp "$cfg/plugins/known_marketplaces.json" "$T/km.json"; echo '{}' >"$cfg/plugins/known_marketplaces.json"
t  "a repo check-installs can't read: said so, not current" 0 "Kit installs couldn't be checked in: alpha beta" "$status"
tn "…and never 'current'"                           0 'current'            "$status"
cp "$T/km.json" "$cfg/plugins/known_marketplaces.json"
jq --arg a "$pa" '.plugins["kit-gone@agent-skills-kit"] = [{scope: "project", projectPath: $a, version: "1.0.0"}]' "$cfg/plugins/installed_plugins.json" >"$T/i.json" && mv "$T/i.json" "$cfg/plugins/installed_plugins.json"
jq '.enabledPlugins["kit-gone@agent-skills-kit"] = true' "$T/alpha/.claude/settings.json" >"$T/s.json" && mv "$T/s.json" "$T/alpha/.claude/settings.json"
t  "a plugin needing a person (NO-CATALOG) is counted" 0 '0 behind, 0 missing, 1 needing a look, in alpha' "$status"
installs 2.0.0 2.0.0; echo '{"enabledPlugins": {"kit-dev@agent-skills-kit": true}}' >"$T/alpha/.claude/settings.json"

# With no saved tips, the date in .harvest-sources is the baseline, as for the scan.
rm "$HARVEST_STATE_DIR/$(state_id "$T/beta").tips"
printf '%s\n' "$T/alpha" "$T/beta 2099-01-01" >"$HARVEST_SOURCES"
t  "no tips: counted since the first-harvest date"  0 'No agent-file commits in any source repo' "$status"
printf '%s\n' "$T/alpha" "$T/beta" >"$HARVEST_SOURCES"; mark beta

# Kit candidates have their own file: a source whose profile still has the section is
# named to the user and counted for the session, until the section is gone.
printf '\n## Kit candidates\n\n- KC-1 [open] 2026-12-01 (new): still in the profile.\n' >>"$T/beta/.claude/project-profile.md"
git -C "$T/beta" commit -qam "the old section"; mark beta
t  "a source with Kit candidates still in its profile is named" 0 'Kit candidates still in the profile: beta\. They have their own file now: scripts/harvest-cleanup\.sh writes each repo.s move as a patch, to apply once that repo.s kit-dev is 1\.0\.0 or later' "$status"
unmoved_session() { "$status" --hook | jq -r '.hookSpecificOutput.additionalContext' | grep 'still in the profile'; }
t  "…and counted, not named, in the session's copy" 0 '^- Source repos with Kit candidates still in the profile: 1\. ' unmoved_session
tn "…never by name there"                           0 'beta'               unmoved_session
printf '# Kit candidates\n\n- KC-2 [open] 2026-12-02 (new): written in the file.\n' >"$T/beta/.claude/kit-candidates.md"
git -C "$T/beta" add -A; git -C "$T/beta" commit -qm "a candidate in the file"
t  "a commit to the candidates file alone counts as an agent-file commit" 0 'beta \(1\)' "$status"
printf '# Profile\n' >"$T/beta/.claude/project-profile.md"
git -C "$T/beta" commit -qam "the section moved out"; mark beta
tn "once the section is gone, so is the line"       0 'still in the profile' "$status"
# The default branch is found without asking a remote: a session start stays offline.
# (A git that logs each call, in front of the real one.)
git -C "$T/beta" remote add origin "$T/nowhere.git"
mkdir -p "$T/gitbin"
printf '#!/usr/bin/env bash\necho "$*" >>"%s"\nexec "%s" "$@"\n' "$T/git.log" "$(type -P git)" >"$T/gitbin/git"; chmod +x "$T/gitbin/git"
remote_calls() { : >"$T/git.log"; PATH=$T/gitbin:$PATH "$status" >/dev/null; grep -E 'ls-remote|fetch' "$T/git.log" || echo "no remote calls"; }
t  "finding the default branch asks no remote"      0 '^no remote calls$'  remote_calls
logged() { : >"$T/git.log"; PATH=$T/gitbin:$PATH "$status" >/dev/null; grep -c 'rev-parse' "$T/git.log"; }
t  "…and the logging git really was the one used"   0 '^[1-9]'             logged
git -C "$T/beta" remote remove origin

printf '%s\n' "$T/alpha" "$T/not-a-repo" >"$HARVEST_SOURCES"; mkdir -p "$T/not-a-repo"
t  "a source that isn't a repo is a note, still exit 0" 0 'Not readable as git repos: not-a-repo' "$status"
no_sources() { HARVEST_SOURCES=$T/none "$status"; }
# In a linked worktree of the kit, the local files come from the main clone.
git init -q -b main "$T/kitclone" && mkdir -p "$T/kitclone/scripts/lib" "$T/kitclone/plugins/kit-dev/skills/project-profile"
cp "$status" "$T/kitclone/scripts/"; cp "$KIT/scripts/lib/repo.sh" "$T/kitclone/scripts/lib/"
cp "$KIT/plugins/kit-dev/skills/project-profile/check-installs.sh" "$T/kitclone/plugins/kit-dev/skills/project-profile/"
git -C "$T/kitclone" add -A && git -C "$T/kitclone" commit -qm kit && git -C "$T/kitclone" worktree add -q "$T/kitwt" -b wt
cp "$HARVEST_SOURCES" "$T/kitclone/.harvest-sources"
from_worktree() { env -u HARVEST_SOURCES -u HARVEST_STATE_DIR -u HARVEST_IDEAS "$T/kitwt/scripts/kit-status.sh"; }
t  "a worktree of the kit reads the main clone's sources" 0 'Kit harvest status' from_worktree
t  "no sources file: nothing at all, exit 0"        0 '^$'                 no_sources
fast() { s=$(date +%s); "$status" >/dev/null; e=$(date +%s); [ $((e - s)) -le 3 ] && echo fast; }
t  "it stays fast (a few seconds at most here)"     0 '^fast$'             fast
# It only reads: the state directory is the same before and after a run.
read_only() { a=$(ls -lT "$HARVEST_STATE_DIR" 2>/dev/null || ls -l --time-style=full-iso "$HARVEST_STATE_DIR"); "$status" >/dev/null
	b=$(ls -lT "$HARVEST_STATE_DIR" 2>/dev/null || ls -l --time-style=full-iso "$HARVEST_STATE_DIR"); [ "$a" = "$b" ] && echo "read-only"; }
t  "it writes nothing to the state directory"       0 '^read-only$'        read_only

done_testing
