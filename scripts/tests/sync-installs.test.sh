#!/usr/bin/env bash
# Cases for scripts/sync-installs.sh, against throwaway source repos, a fake Claude
# config directory (CLAUDE_CONFIG_DIR), and a stub `claude` whose `plugin update` and
# `plugin install` record an install the way the real CLI does. Nothing here reads or
# changes the real ~/.claude or the real source repos.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
sync=$KIT/scripts/sync-installs.sh
if ! command -v python3 >/dev/null; then
	if [ -n "${CI:-}" ]; then echo "  ✘ these cases need python3"; exit 2; fi
	echo "  ⚠ skipped: these cases need python3"; exit 0
fi

cfg=$T/config
catalog=$cfg/plugins/marketplaces/agent-skills-kit
# TMPDIR inside $T: the script keeps its backup directories, and they're removed with $T.
export CLAUDE_CONFIG_DIR=$cfg HOME=$T/home HARVEST_SOURCES=$T/sources TMPDIR=$T/tmp
mkdir -p "$HOME" "$cfg/plugins" "$TMPDIR"
for p in kit-dev:2.0.0 kit-ci:3.0.0; do
	mkdir -p "$catalog/plugins/${p%%:*}/.claude-plugin"
	printf '{"name": "%s", "version": "%s"}\n' "${p%%:*}" "${p#*:}" >"$catalog/plugins/${p%%:*}/.claude-plugin/plugin.json"
done
# kit-dev's changelog in the catalog: two entries above the installed 1.0.0, the entry
# for 1.0.0 itself, and one above the catalog's version (a changelog ahead of its bump).
cat >"$catalog/plugins/kit-dev/CHANGELOG.md" <<'LOG'
# Changelog

## 2.1.0 (not released)

- Ahead of the catalog.

## 2.0.0 (2026-02-01)

- **Breaking:** the second change.

## 1.10.0 (2026-01-15)

- The first change.

## 1.9.0 (2026-01-10)

- The ninth.

## 1.0.0 (2026-01-01)

- What the repo already has.
LOG
cat >"$cfg/plugins/known_marketplaces.json" <<JSON
{"agent-skills-kit": {"source": {"source": "github", "repo": "o/agent-skills-kit"}, "installLocation": "$catalog", "lastUpdated": "2026-01-01T00:00:00Z"}}
JSON
echo '{"version": 2, "plugins": {}}' >"$cfg/plugins/installed_plugins.json"

# The stub CLI. STUB_FAIL=<plugin> fails that plugin's command; STUB_REORDER rewrites
# settings.json with sorted keys (same content); STUB_CHANGE adds a key to it.
mkdir -p "$T/bin"
cat >"$T/bin/claude" <<'STUB'
#!/usr/bin/env bash
echo "$PWD: $*" >>"$STUB_LOG"
installs=$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json
case "$1 $2" in
	"plugin marketplace") [ -z "${STUB_REFRESH_FAILS:-}" ] || { echo "stub: offline" >&2; exit 1; }; exit 0 ;;
	"plugin update" | "plugin install") ;;
	*) echo "stub: unexpected: $*" >&2; exit 64 ;;
esac
plugin=${3%@*} scope=project
[ "$4" != --scope ] || scope=$5
[ "${STUB_FAIL:-}" != "$plugin" ] || { echo "stub: failed $plugin" >&2; exit 1; }
version=$(jq -r .version "$CLAUDE_CONFIG_DIR/plugins/marketplaces/agent-skills-kit/plugins/$plugin/.claude-plugin/plugin.json")
here=$(pwd -P)
jq --arg k "$plugin@agent-skills-kit" --arg p "$here" --arg v "$version" --arg s "$scope" \
	'.plugins[$k] = ([(.plugins[$k] // [])[] | select(.projectPath != $p)] + [{scope: $s, projectPath: $p, version: $v}])' \
	"$installs" >"$installs.tmp" && mv "$installs.tmp" "$installs"
if [ -n "${STUB_REORDER:-}" ]; then jq -S . .claude/settings.json >.claude/s.tmp && mv .claude/s.tmp .claude/settings.json; fi
# STUB_READ_STDIN: read a line, as a prompt would. STUB_BREAK_INSTALLS: leave the
# installs file in a shape check-installs can't read.
if [ -n "${STUB_READ_STDIN:-}" ]; then IFS= read -r answer && echo "stub read: $answer" >>"$STUB_LOG"; fi
if [ -n "${STUB_BREAK_INSTALLS:-}" ]; then echo '[]' >"$installs"; fi
if [ -n "${STUB_CREATE_LOCAL:-}" ]; then echo '{}' >.claude/settings.local.json; fi
if [ -n "${STUB_CHANGE:-}" ]; then jq '. + {"addedByCli": true}' .claude/settings.json >.claude/s.tmp && mv .claude/s.tmp .claude/settings.json; fi
echo "updated $plugin to $version"
STUB
chmod +x "$T/bin/claude"
export PATH=$T/bin:$PATH STUB_LOG=$T/stub.log

# new_repo <name> <settings json>: a repo with a remote, settings, and the template as
# its profile on main.
new_repo() {
	git init -q --bare "$T/$1.git"
	git init -q -b main "$T/$1"
	mkdir -p "$T/$1/.claude"
	printf '%s\n' "$2" >"$T/$1/.claude/settings.json"
	cp "$KIT/plugins/kit-dev/skills/project-profile/template.md" "$T/$1/.claude/project-profile.md"
	git -C "$T/$1" add -A && git -C "$T/$1" commit -qm start
	git -C "$T/$1" remote add origin "$T/$1.git" && git -C "$T/$1" push -q origin main 2>/dev/null
	git -C "$T/$1" remote set-head origin main
}
both='{"zeta": 1, "enabledPlugins": {"kit-dev@agent-skills-kit": true, "kit-ci@agent-skills-kit": true}}'
new_repo alpha "$both"
new_repo beta '{"enabledPlugins": {"kit-ci@agent-skills-kit": true}}'
pa=$(cd "$T/alpha" && pwd -P)
# alpha: kit-dev behind, kit-ci current. beta: kit-ci missing.
jq --arg p "$pa" '.plugins = {"kit-dev@agent-skills-kit": [{scope: "project", projectPath: $p, version: "1.0.0"}],
	"kit-ci@agent-skills-kit": [{scope: "project", projectPath: $p, version: "3.0.0"}]}' \
	"$cfg/plugins/installed_plugins.json" >"$T/i.json" && cp "$T/i.json" "$T/installs.start" && mv "$T/i.json" "$cfg/plugins/installed_plugins.json"
printf '%s\n' "$T/alpha" "$T/beta" >"$HARVEST_SOURCES"
reset() { cp "$T/installs.start" "$cfg/plugins/installed_plugins.json"; printf '%s\n' "$both" >"$T/alpha/.claude/settings.json"; : >"$STUB_LOG"; }
calls() { cat "$STUB_LOG"; }
settings_bytes() { cksum <"$T/alpha/.claude/settings.json"; }
start_bytes=$(printf '%s\n' "$both" | cksum)

# --- dry run -----------------------------------------------------------------------------
reset
t  "--dry-run says what it would run"               0 'would run: claude plugin update kit-dev@agent-skills-kit --scope project' "$sync" --dry-run
t  "…and the install for a missing plugin"          0 'would run: claude plugin install kit-ci@agent-skills-kit --scope project' "$sync" --dry-run
dry_calls() { reset; "$sync" --dry-run >/dev/null; grep -c 'plugin update\|plugin install' "$STUB_LOG" || true; }
t  "…but runs no update or install"                 0 '^0$'                dry_calls
t  "…and says what it did change: only the catalog cache" 0 'dry run: nothing was installed, and no repo was changed; the cached catalog was refreshed' "$sync" --dry-run

t  "…and what the update would bring: the range, and the repo" 0 '^  kit-dev: alpha 1\.0\.0 → 2\.0\.0$' "$sync" --dry-run
t  "…under a heading that says nothing arrived yet" 0 "^What an update would bring \\(each plugin.s CHANGELOG\\.md, newest first\\):\$" "$sync" --dry-run

# --- a real run ----------------------------------------------------------------------------
reset
t  "a run updates, installs, and ends ok"           0 'every source repo.s kit plugins are up to date' "$sync"
t  "…the behind plugin was updated from the repo"   0 "^$pa: plugin update kit-dev@agent-skills-kit --scope project$" calls
t  "…the missing one installed in its repo"         0 'beta: plugin install kit-ci@agent-skills-kit --scope project$' calls
tn "…and the current one left alone"                0 "^$pa: plugin (update|install) kit-ci" calls
again() { "$sync" >/dev/null; "$sync"; }
tn "…and nothing arrived"                           0 'What arrived' again
two_repos() { reset; jq --arg p "$(cd "$T/beta" && pwd -P)" '.plugins["kit-ci@agent-skills-kit"] += [{scope: "project", projectPath: $p, version: "2.9.0"}]' "$cfg/plugins/installed_plugins.json" >"$T/t.json" && mv "$T/t.json" "$cfg/plugins/installed_plugins.json"; "$sync"; }
t  "a plugin with no changelog in the catalog is said, not skipped" 0 "^      \\(no CHANGELOG\\.md for it in the catalog: $catalog/plugins/kit-ci/CHANGELOG\\.md\\)\$" two_repos
# Two repos that started from different versions: one block, over the widest range.
wide() { reset; jq --arg a "$pa" --arg p "$(cd "$T/beta" && pwd -P)" '.plugins["kit-dev@agent-skills-kit"] = [{scope: "project", projectPath: $a, version: "1.10.0"}, {scope: "project", projectPath: $p, version: "1.9.0"}]' "$cfg/plugins/installed_plugins.json" >"$T/w.json" && mv "$T/w.json" "$cfg/plugins/installed_plugins.json"
	printf '%s\n' '{"enabledPlugins": {"kit-ci@agent-skills-kit": true, "kit-dev@agent-skills-kit": true}}' >"$T/beta/.claude/settings.json"; "$sync" >"$T/wide.out" 2>&1; local rc=$?; cat "$T/wide.out"; git -C "$T/beta" checkout -q -- .claude/settings.json; return $rc; }
t  "two repos on different versions: each one's range on one line" 0 '^  kit-dev: alpha 1\.10\.0 → 2\.0\.0; beta 1\.9\.0 → 2\.0\.0$' wide
t  "…and the entries once, from the oldest version up (1.9.0 is below 1.10.0)" 0 '^1$' grep -c '^      - The first change\.$' "$T/wide.out"
tn "…not the oldest version's own entry"            0 'The ninth' cat "$T/wide.out"
gap() { reset; printf '# Changelog\n\n## 1.0.0\n\n- Old.\n' >"$T/short.md"; cp "$catalog/plugins/kit-dev/CHANGELOG.md" "$T/full.md"; cp "$T/short.md" "$catalog/plugins/kit-dev/CHANGELOG.md"; "$sync"; rc=$?; cp "$T/full.md" "$catalog/plugins/kit-dev/CHANGELOG.md"; return $rc; }
t  "a changelog with no entry in the range is said" 0 '^      \(no entry above 1\.0\.0, up to 2\.0\.0, in ' gap
failed_update() { reset; STUB_FAIL=kit-dev "$sync"; }
tn "an update that failed brought nothing"          1 'What arrived|^  kit-dev: ' failed_update
table() { reset; "$sync"; }
t  "the table shows before and after"               0 'kit-dev +2\.0\.0 +2\.0\.0 +BEHIND +ok \(was 1\.0\.0\)' table
t  "…and the changelog entries that arrived, newest first" 0 '^      ## 2\.0\.0 \(2026-02-01\)$' table
t  "…each with its text"                            0 '^      - \*\*Breaking:\*\* the second change\.$' table
t  "…every version above the one the repo had (1.10.0 is above 1.0.0)" 0 '^      - The first change\.$' table
tn "…not the entry for the version it already had"  0 'What the repo already has' table
tn "…nor one above the version it got"              0 'Ahead of the catalog' table
t  "…named with the range and the repo that got it" 0 '^  kit-dev: alpha 1\.0\.0 → 2\.0\.0$' table
tn "…a new install prints no entries"               0 '^  kit-ci: ' table
t  "a second run has nothing to do"                 0 'kit-dev +2\.0\.0 +2\.0\.0 +ok +ok'        again
same() { [ "$(settings_bytes)" = "$start_bytes" ] && echo "byte-identical"; }
t  "settings.json is byte-identical afterwards"     0 'byte-identical'     same

# --- settings the CLI rewrote ----------------------------------------------------------------
reset
reorder() { STUB_REORDER=1 "$sync"; }
t  "keys reordered by the CLI: original bytes restored" 0 'reordered by the CLI; original bytes restored' reorder
t  "…byte-identical again"                          0 'byte-identical'     same
reset
change() { STUB_CHANGE=1 "$sync"; }
t  "content changed by the CLI: restored, reported, exit 1" 1 "the CLI changed its content; original restored. The CLI's version: /" change
t  "…byte-identical to the original"                0 'byte-identical'     same
# The run names its own backup directory; earlier runs' directories are there too.
cli_version() {
	reset
	d=$(STUB_CHANGE=1 "$sync" 2>/dev/null | sed -n 's/^Backups and logs: //p')
	jq -r '.addedByCli' "$(find "$d" -name 'settings.json.from-cli' | head -1)"
}
t  "…with the CLI's version saved"                  0 '^true$'             cli_version
reset
created() { STUB_CREATE_LOCAL=1 "$sync"; }
t  "a settings file the CLI created is removed again, exit 1" 1 'settings.local.json: created by the CLI; removed again' created
t  "…and is gone from the repo"                     0 '^gone$'             sh -c "[ -e '$T/alpha/.claude/settings.local.json' ] && echo there || echo gone"

# --- failures ----------------------------------------------------------------------------------
reset
fail() { STUB_FAIL=kit-dev "$sync"; }
t  "a failed update is reported, exit 1"            1 'kit-dev: the command failed:' fail
t  "…with what the CLI said"                        1 'stub: failed kit-dev' fail
others() { reset; STUB_FAIL=kit-dev "$sync" >/dev/null 2>&1; cat "$STUB_LOG"; }
t  "…and the other repos are still done"            0 'beta: plugin install kit-ci@agent-skills-kit' others
reset
refresh_fails() { STUB_REFRESH_FAILS=1 "$sync"; }
t  "a failed catalog refresh stops everything, exit 2" 2 'the catalog refresh failed; nothing was changed' refresh_fails
nothing_ran() { reset; STUB_REFRESH_FAILS=1 "$sync" >/dev/null 2>&1; grep -c 'plugin update\|plugin install' "$STUB_LOG" || true; }
t  "…before any update"                             0 '^0$'                nothing_ran

# A plugin no command can fix (renamed out of the catalog) still makes the run exit 1.
reset
jq --arg p "$pa" '.plugins["kit-ghost@agent-skills-kit"] = [{scope: "project", projectPath: $p, version: "1.0.0"}]' \
	"$cfg/plugins/installed_plugins.json" >"$T/g.json" && mv "$T/g.json" "$cfg/plugins/installed_plugins.json"
jq '.enabledPlugins["kit-ghost@agent-skills-kit"] = true' "$T/alpha/.claude/settings.json" >"$T/g.json" && mv "$T/g.json" "$T/alpha/.claude/settings.json"
t  "a plugin left not ok, with nothing failed, is exit 1" 1 'alpha: not every plugin is ok' "$sync"
t  "…shown in the table as it is"                   1 'kit-ghost .* NO-CATALOG'  "$sync"
reset

# A command that reads stdin (a prompt) gets nothing, and the plugins after it still run.
reset
jq --arg p "$pa" '.plugins["kit-ci@agent-skills-kit"] = [{scope: "project", projectPath: $p, version: "1.0.0"}]' \
	"$cfg/plugins/installed_plugins.json" >"$T/s.json" && mv "$T/s.json" "$cfg/plugins/installed_plugins.json"
stdin_runs() { STUB_READ_STDIN=1 "$sync" >/dev/null 2>&1; grep -c "^$pa: plugin update" "$STUB_LOG"; }
t  "a prompt can't eat the next plugin's row"       0 '^2$'                stdin_runs
tn "…it reads nothing"                              0 'stub read: kit'     cat "$STUB_LOG"
# The check after the changes can't run: the run fails, not passes.
reset
broken_after() { STUB_BREAK_INSTALLS=1 "$sync"; }
t  "the check after the changes failing is a failure" 1 "check-installs couldn't run after the changes" broken_after
tn "…never the green line"                          1 'up to date'         broken_after

# --- user scope, and a local marketplace -------------------------------------------------------
reset
jq '.plugins["kit-dev@agent-skills-kit"] = [{scope: "user", version: "1.0.0"}]' \
	"$cfg/plugins/installed_plugins.json" >"$T/u.json" && mv "$T/u.json" "$cfg/plugins/installed_plugins.json"
t  "a user-scope plugin is reported once, for you to update" 1 'kit-dev is installed for you at user scope and is behind\. Update it once yourself: claude plugin update kit-dev@agent-skills-kit --scope user' "$sync"
tn "…and a dry run doesn't list its changelog as something this run would bring" 1 '^  kit-dev: ' "$sync" --dry-run
user_runs() { : >"$STUB_LOG"; "$sync" >/dev/null 2>&1; grep -c 'scope user' "$STUB_LOG" || true; }
t  "…and not updated from each repo"                0 '^0$'                user_runs
reset
cp "$cfg/plugins/known_marketplaces.json" "$T/km.json"
jq '."agent-skills-kit".source = {source: "directory", path: "/somewhere/agent-skills-kit"}' "$T/km.json" >"$cfg/plugins/known_marketplaces.json"
t  "a marketplace from a local directory is refused, exit 2" 2 "registered from 'directory', not GitHub" "$sync"
local_runs() { : >"$STUB_LOG"; "$sync" >/dev/null 2>&1; grep -c 'plugin update\|plugin install' "$STUB_LOG" || true; }
t  "…before anything is installed"                  0 '^0$'                local_runs
t  "…but --dry-run still reports, with the warning" 0 "registered from 'directory'" "$sync" --dry-run
cp "$T/km.json" "$cfg/plugins/known_marketplaces.json"

# --- branches and profiles ---------------------------------------------------------------------
reset
git -C "$T/alpha" switch -q -c feature
printf '%s\n' '{"enabledPlugins": {"kit-ci@agent-skills-kit": true}}' >"$T/alpha/.claude/settings.json"
git -C "$T/alpha" commit -qam "this branch drops kit-dev"
t  "a plugin only the base branch enables is reported" 0 'kit-dev: enabled on the base branch only' "$sync" --dry-run
tn "…and not installed from this checkout"          0 'would run: claude plugin update kit-dev' "$sync" --dry-run
git -C "$T/alpha" switch -q main
# beta's profile on main: one template line gone, one extra.
awk '!/^- \*\*Scoped runs:\*\*/' "$T/beta/.claude/project-profile.md" >"$T/p.md"
printf '\n- **Deploy target:** a line the template lacks\n' >>"$T/p.md"
cp "$T/p.md" "$T/beta/.claude/project-profile.md"
git -C "$T/beta" commit -qam "drift" && git -C "$T/beta" push -q origin main 2>/dev/null
t  "a template line the profile lacks is missing"   0 'missing: Test → Scoped runs' "$sync" --dry-run
t  "a line the template lacks is extra"             0 'extra: +Audit → Deploy target' "$sync" --dry-run
t  "a profile that matches says so"                 0 'profile \(origin/main\): matches the template' "$sync" --dry-run
tn "a profile with no candidates section has nothing to move" 0 'move:' "$sync" --dry-run
# Kit candidates have their own file. A profile that still has the section (here with a
# label under it too) has a move to make: it isn't reported as an extra heading.
printf '\n## Kit candidates\n\n- **Stray label:** under the old section\n- KC-1 [open] 2026-12-01 (new): still in the profile.\n' >>"$T/beta/.claude/project-profile.md"
git -C "$T/beta" commit -qam "the old section" && git -C "$T/beta" push -q origin main 2>/dev/null
t  "a profile that still has Kit candidates is reported as a move" 0 'move: +the Kit candidates section, to \.claude/kit-candidates\.md \(scripts/harvest-cleanup\.sh writes the patch; apply it once the repo.s kit-dev is 1\.0\.0 or later\)' "$sync" --dry-run
tn "…not as an extra heading"                       0 'extra: +Kit candidates' "$sync" --dry-run
t  "…and the other drift is still listed"           0 'extra: +Audit → Deploy target' "$sync" --dry-run
# The candidates file's comment is the line format: one that isn't the template's is drift.
cand_template=$KIT/plugins/kit-dev/skills/project-profile/kit-candidates-template.md
cp "$cand_template" "$T/alpha/.claude/kit-candidates.md"
git -C "$T/alpha" add -A && git -C "$T/alpha" commit -qm "a candidates file" && git -C "$T/alpha" push -q origin main 2>/dev/null
alpha_part() { "$sync" --dry-run | sed -n '/^#* alpha /,/^#* beta /p'; }
t  "a candidates file with the template's comment is no drift" 0 'profile \(origin/main\): matches the template' alpha_part
sed 's/waiting for a harvest/an earlier wording/' "$cand_template" >"$T/alpha/.claude/kit-candidates.md"
git -C "$T/alpha" commit -qam "an older comment" && git -C "$T/alpha" push -q origin main 2>/dev/null
t  "a candidates file with another comment is reported" 0 "\\.claude/kit-candidates\\.md: its format comment isn't the template's" alpha_part
tn "…and the profile no longer 'matches'"           0 'matches the template' alpha_part
printf '# Kit candidates\n\nnone yet\n' >"$T/alpha/.claude/kit-candidates.md"
git -C "$T/alpha" commit -qam "no comment" && git -C "$T/alpha" push -q origin main 2>/dev/null
t  "…and so is one with no comment"                 0 "\\.claude/kit-candidates\\.md: its format comment isn't the template's" alpha_part

# --- setup -------------------------------------------------------------------------------------
# A kit with no candidates template can't compare anything: the run stops before it starts.
mkdir -p "$T/kc/scripts/lib" "$T/kc/plugins/kit-dev/skills/project-profile"
cp "$sync" "$T/kc/scripts/"; cp "$KIT/scripts/lib/repo.sh" "$T/kc/scripts/lib/"
cp "$KIT/plugins/kit-dev/skills/project-profile/template.md" "$KIT/plugins/kit-dev/skills/project-profile/check-installs.sh" "$KIT/plugins/kit-dev/skills/project-profile/check-profile.sh" "$T/kc/plugins/kit-dev/skills/project-profile/"
t  "no candidates template in the kit, exit 2"      2 'sync-installs: no .*/kit-candidates-template\.md' "$T/kc/scripts/sync-installs.sh" --dry-run
# A kit whose shipped profile check is missing can't read any headings: stop, don't
# report every profile as all extra.
mkdir -p "$T/kh/scripts/lib" "$T/kh/plugins/kit-dev/skills/project-profile"
cp "$sync" "$T/kh/scripts/"; cp "$KIT/scripts/lib/repo.sh" "$T/kh/scripts/lib/"
cp "$KIT/plugins/kit-dev/skills/project-profile/template.md" "$KIT/plugins/kit-dev/skills/project-profile/kit-candidates-template.md" "$KIT/plugins/kit-dev/skills/project-profile/check-installs.sh" "$T/kh/plugins/kit-dev/skills/project-profile/"
t  "no check-profile.sh in the kit: exit 2, before any repo is read" 2 "sync-installs: couldn.t read the template.s headings" "$T/kh/scripts/sync-installs.sh" --dry-run
printf '%s\n' "$T/not-a-repo" >"$T/sources2"; mkdir -p "$T/not-a-repo"
not_repo() { HARVEST_SOURCES=$T/sources2 "$sync" --dry-run; }
t  "a source that isn't a git repo is reported, exit 1" 1 'not a git repo' not_repo
no_sources() { HARVEST_SOURCES=$T/none "$sync"; }
t  "no sources file, exit 2"                        2 'no .*none'          no_sources
t  "an unknown argument"                            2 'usage'              "$sync" --nope
real_sources_sum=$( [ -f "$KIT/.harvest-sources" ] && cksum <"$KIT/.harvest-sources" || echo none )
real_untouched() { [ "$( [ -f "$KIT/.harvest-sources" ] && cksum <"$KIT/.harvest-sources" || echo none )" = "$real_sources_sum" ] && echo untouched; }
t  "the kit's own .harvest-sources is never touched" 0 '^untouched$'      real_untouched
backups() { find "$TMPDIR" -maxdepth 1 -name "kit-sync.*" | head -1; }
t  "backups go to TMPDIR (kept, and gone with this test's scratch dir)" 0 "^$T/tmp/kit-sync\\." backups

done_testing
