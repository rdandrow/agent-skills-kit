#!/usr/bin/env bash
# Cases for plugins/kit-dev/skills/project-profile/check-installs.sh, against a fake
# Claude config directory (CLAUDE_CONFIG_DIR) and a stub `claude` whose
# `plugin marketplace update` moves the cached catalog to newer versions, the way a
# real refresh does. Nothing here reads or changes the real ~/.claude.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
script=$KIT/plugins/kit-dev/skills/project-profile/check-installs.sh
# The script itself needs python3. Without it these cases are skipped locally (with
# a warning) and fail in CI, like a missing tool in check.sh.
if ! command -v python3 >/dev/null; then
	if [ -n "${CI:-}" ]; then echo "  ✘ these cases need python3"; exit 2; fi
	echo "  ⚠ skipped: these cases need python3"; exit 0
fi

cfg=$T/config
catalog=$cfg/plugins/marketplaces/agent-skills-kit
repo=$T/repo
export CLAUDE_CONFIG_DIR=$cfg HOME=$T/home
mkdir -p "$HOME" "$cfg/plugins" "$repo/.claude"
git init -q -b main "$repo"

catalog_version() { # <plugin> <version>
	mkdir -p "$catalog/plugins/$1/.claude-plugin"
	printf '{"name": "%s", "version": "%s"}\n' "$1" "$2" >"$catalog/plugins/$1/.claude-plugin/plugin.json"
}
# The cache as it was at the last refresh: kit-dev 1.0.0, kit-ci 2.0.0.
reset_catalog() { rm -rf "$catalog"; catalog_version kit-dev 1.0.0; catalog_version kit-ci 2.0.0; }
reset_catalog
cat >"$cfg/plugins/known_marketplaces.json" <<JSON
{"agent-skills-kit": {"installLocation": "$catalog", "lastUpdated": "2026-01-01T00:00:00Z", "autoUpdate": true}}
JSON
real_repo=$(cd "$repo" && pwd -P)
installed() { # <kit-dev version> <kit-ci version>
	cat >"$cfg/plugins/installed_plugins.json" <<JSON
{"version": 2, "plugins": {
  "kit-dev@agent-skills-kit": [{"scope": "project", "projectPath": "$real_repo", "version": "$1"}],
  "kit-ci@agent-skills-kit": [{"scope": "project", "projectPath": "$real_repo", "version": "$2"}]
}}
JSON
}
installed 1.0.0 2.0.0
cat >"$repo/.claude/settings.json" <<'JSON'
{"enabledPlugins": {"kit-dev@agent-skills-kit": true, "kit-ci@agent-skills-kit": true, "other@elsewhere": true}}
JSON

# The stub CLI: a refresh publishes kit-dev 1.1.0 (kit-ci is unchanged). It logs its
# calls, and REFRESH_FAILS makes the refresh fail.
mkdir -p "$T/bin"
cat >"$T/bin/claude" <<STUB
#!/usr/bin/env bash
echo "\$*" >>"$T/claude.log"
[ "\$*" = "plugin marketplace update agent-skills-kit" ] || { echo "stub: unexpected: \$*" >&2; exit 64; }
[ -z "\${REFRESH_FAILS:-}" ] || { echo "stub: network down" >&2; exit 1; }
mkdir -p "$catalog/plugins/kit-dev/.claude-plugin"
printf '{"name": "kit-dev", "version": "1.1.0"}\n' >"$catalog/plugins/kit-dev/.claude-plugin/plugin.json"
STUB
chmod +x "$T/bin/claude"
PATH=$T/bin:$PATH
cd "$repo" || exit 2

check() { "$script" "$@"; }
calls() { cat "$T/claude.log" 2>/dev/null; }
fresh() { reset_catalog; rm -f "$T/claude.log"; }

# --- the default refreshes ---------------------------------------------------------------
fresh
t  "by default the catalog is refreshed first"        1 'kit-dev +1\.0\.0 \(project\) +1\.1\.0 +BEHIND' check
t  "…through the CLI, once"                           0 '^plugin marketplace update agent-skills-kit$' calls
t  "…and the header says it was refreshed just now"   1 'just now'               check
t  "…with the update command to run"                  1 'claude plugin update kit-dev@agent-skills-kit --scope project' check
tn "a plugin from another marketplace is ignored"     1 'other'                  check
fresh
t  "--refresh is the same as the default"             1 'kit-dev .* BEHIND'      check --refresh
installed 1.1.0 2.0.0; fresh
t  "everything current after a refresh: exit 0"       0 'kit-dev +1\.1\.0 \(project\) +1\.1\.0 +ok$' check
t  "…and it says the refreshed catalog was used"      0 'freshly refreshed catalog' check
installed 1.0.0 2.0.0

# --- --offline compares with the cache, and says so ------------------------------------------
fresh
t  "--offline doesn't call the CLI"                   0 'ok \(cache\)'           check --offline
t  "…so nothing was refreshed"                        1 ''                       calls
t  "--offline: ok reads 'ok (cache)'"                 0 'kit-dev +1\.0\.0 \(project\) +1\.0\.0 +ok \(cache\)' check --offline
t  "…the header says the catalog wasn't refreshed"    0 'NOT refreshed now \(--offline\)' check --offline
t  "…and the closing note says it may be stale"       0 'CACHED catalog, which may be stale' check --offline
offline_no_cli() { PATH=/usr/bin:/bin "$script" --offline; }
t  "--offline works without the claude CLI"           0 'ok \(cache\)'           offline_no_cli

# --- when the refresh can't happen ---------------------------------------------------------------
no_cli() { PATH=/usr/bin:/bin "$script"; }
t  "no claude CLI: exit 2, saying why"                2 'refreshing the catalog needs the claude CLI' no_cli
t  "…and still reporting, against the cache"          2 'kit-dev +1\.0\.0 \(project\) +1\.0\.0 +ok \(cache\)' no_cli
t  "…pointing at --offline"                           2 'rerun with --offline' no_cli
failing() { REFRESH_FAILS=1 "$script"; }
t  "a failed refresh: exit 2, not a stale ok"         2 'the catalog refresh failed' failing
t  "…the header says it's the cached copy"            2 'the refresh just FAILED, so this is the cached copy' failing
installed 1.0.0 1.0.0
t  "…and something behind in the cache still exits 2" 2 'kit-ci .* BEHIND' failing
installed 1.0.0 2.0.0
echo '{"enabledPlugins": {"kit-dev@agent-skills-kit": false, "kit-ci@agent-skills-kit": false}}' >"$repo/.claude/settings.local.json"
t  "no kit plugins enabled: a failed refresh doesn't matter" 0 'No agent-skills-kit plugins are enabled' failing
rm -f "$repo/.claude/settings.local.json"
mv "$cfg/plugins/known_marketplaces.json" "$T/km.json"; echo '{}' >"$cfg/plugins/known_marketplaces.json"
t  "no marketplace entry: the add command, not just a failed refresh" 2 'claude plugin marketplace add rdandrow/agent-skills-kit' failing
mv "$T/km.json" "$cfg/plugins/known_marketplaces.json"

# --- --tsv, for scripts ------------------------------------------------------------------------
fresh
t  "--tsv: one row per plugin, behind with its action" 1 $'^kit-dev\t1\\.0\\.0\t1\\.1\\.0\tBEHIND\tupdate project\trefreshed$' check --tsv
t  "--tsv: a current plugin's action is -"          1 $'^kit-ci\t2\\.0\\.0\t2\\.0\\.0\tok\t-\trefreshed$' check --tsv
tsv_lines() { check --tsv | grep -vc $'\t' || true; }
t  "--tsv: nothing on stdout but the rows"          0 '^0$'                    tsv_lines
fresh
t  "--tsv with --offline: status ok, the cache named apart" 0 $'^kit-dev\t1\\.0\\.0\t1\\.0\\.0\tok\t-\tcache$' check --offline --tsv
cat >"$cfg/plugins/installed_plugins.json" <<JSON
{"version": 2, "plugins": {"kit-dev@agent-skills-kit": [{"scope": "project", "projectPath": "$real_repo", "version": "1.0.0"}]}}
JSON
t  "--tsv: a missing plugin's action is install"    1 $'^kit-ci\t-\t2\\.0\\.0\tMISSING\tinstall\tcache$' check --offline --tsv
installed 1.0.0 2.0.0
# A linked worktree whose install is recorded only for the main checkout: a person
# decides whether to install there, so no action.
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m wt
git -C "$repo" worktree add -q "$T/wt" -b wt-branch 2>/dev/null
mkdir -p "$T/wt/.claude" && cp "$repo/.claude/settings.json" "$T/wt/.claude/"   # not committed in this fixture
main_only() { (cd "$T/wt" && "$script" --offline --tsv); }
t  "--tsv: main-checkout only gets no action"       1 $'^kit-dev\t-\t1\\.0\\.0\tMAIN-ONLY\t-\tcache$' main_only
tsv_failed() { REFRESH_FAILS=1 "$script" --tsv; }
t  "--tsv: a failed refresh still exits 2, and says so" 2 $'^kit-dev\t.*\trefresh-failed$' tsv_failed

# --- arguments ----------------------------------------------------------------------------------
t  "an unknown argument"                              2 'usage: check-installs.sh \[--offline\]' check --nope
t  "--refresh and --offline together are refused"     2 'contradict each other' check --refresh --offline
t  "…in either order"                                 2 'contradict each other' check --offline --refresh
fresh
t  "every argument is read: --offline twice is fine"  0 'ok \(cache\)'         check --offline --offline

# --- the statuses it already had ---------------------------------------------------------------
fresh
cat >"$cfg/plugins/installed_plugins.json" <<JSON
{"version": 2, "plugins": {"kit-dev@agent-skills-kit": [{"scope": "project", "projectPath": "$real_repo", "version": "1.1.0"}]}}
JSON
t  "an enabled plugin with no install: MISSING"       1 'kit-ci +- +2\.0\.0 +MISSING' check --offline
t  "…and the install command for it"                  1 'claude plugin install kit-ci@agent-skills-kit --scope project' check --offline
installed 1.0.0 2.0.0
echo '{"enabledPlugins": {"kit-dev@agent-skills-kit": false, "kit-ci@agent-skills-kit": false}}' >"$repo/.claude/settings.local.json"
t  "local settings can turn every plugin off"         0 'No agent-skills-kit plugins are enabled' check --offline
rm -f "$repo/.claude/settings.local.json"
echo '[]' >"$cfg/plugins/installed_plugins.json"
t  "an installs file of an unexpected shape: exit 2"  2 'unexpected shape'       check --offline
installed 1.0.0 2.0.0
outside() { (cd "$T" && "$script" --offline); }
t  "outside a git repo: exit 2"                       2 'run it inside a git repo' outside

# --- a plugin that is behind: where to read what changed ------------------------------------------
# The refresh publishes kit-dev 1.1.0; this catalog carries its changelog, as a real one does.
with_log() { reset_catalog; printf '# Changelog\n\n## 1.2.0 (not released)\n\n- Ahead of the catalog.\n\n## 1.1.0 (2026-02-01)\n\n- A change.\n\nTo do: fill in the new line.\n\n## 1.0.10\n\n- The tenth patch.\n\n## 1.0.9\n\n- The ninth patch.\n\n## 1.0.0\n\n- What the repo has.\n' >"$catalog/plugins/kit-dev/CHANGELOG.md"; printf '## 2.0.0\n\n- First.\n' >"$catalog/plugins/kit-ci/CHANGELOG.md"; "$script" "$@"; }
t  "a plugin that is behind: its changelog's path, with both versions" 1 "^  kit-dev 1\\.0\\.0 → 1\\.1\\.0: $catalog/plugins/kit-dev/CHANGELOG\\.md\$" with_log
t  "…under a line that says to read it before updating" 1 '^What changed \(read each entry before updating: one may ask something of this repo\):$' with_log
t  "…then the entries above the installed version, newest first" 1 '^      ## 1\.1\.0 \(2026-02-01\)$' with_log
t  "…with their text, what the repo has to do included" 1 '^      To do: fill in the new line\.$' with_log
t  "…every version in between (1.0.10 is above 1.0.0)"  1 '^      - The tenth patch\.$' with_log
tn "…not the installed version's own entry"           1 'What the repo has'     with_log
tn "…nor one above the catalog's version"             1 'Ahead of the catalog'  with_log
tn "…nor the file's title"                            1 '# Changelog'           with_log
from_nine() { installed 1.0.9 2.0.0; with_log "$@"; local rc=$?; installed 1.0.0 2.0.0; return $rc; }
t  "versions are compared as numbers: from 1.0.9, the 1.0.10 entry is new" 1 '^      - The tenth patch\.$' from_nine
tn "…and 1.0.9's own isn't"                           1 'The ninth patch'       from_nine
no_entry() { reset_catalog; printf '## 1.0.0\n\n- Old.\n' >"$catalog/plugins/kit-dev/CHANGELOG.md"; "$script"; }
t  "a changelog with no entry in the range says so" 1 '^      \(no entry above 1\.0\.0, up to 1\.1\.0, in that file: read it\)$' no_entry
t  "…and still names the file"                        1 "^  kit-dev 1\\.0\\.0 → 1\\.1\\.0: $catalog/plugins/kit-dev/CHANGELOG\\.md\$" no_entry
unreadable() { reset_catalog; printf '## 1.1.0\n\n- A change.\n' >"$catalog/plugins/kit-dev/CHANGELOG.md"; chmod 000 "$catalog/plugins/kit-dev/CHANGELOG.md"; "$script"; local rc=$?; chmod 644 "$catalog/plugins/kit-dev/CHANGELOG.md"; return $rc; }
if [ "$(id -u)" != 0 ]; then   # root reads a file whatever its mode
	t  "a changelog that can't be read is said, not called empty" 1 "^      \\(couldn.t read that file: open it yourself before updating\\)\$" unreadable
	tn "…in those words only"                           1 'no entry above'        unreadable
fi
tn "…a current plugin's changelog isn't listed"       1 'kit-ci/CHANGELOG'      with_log
tn "…and --tsv stays rows only"                       1 'What changed'          with_log --tsv
fresh
tn "a catalog with no changelog for it: nothing is promised" 1 'What changed'   check
installed 1.1.0 2.0.0
tn "nothing behind: no changelog line"                0 'What changed'          with_log
installed 1.0.0 2.0.0

# --- local skills with a kit skill's name ----------------------------------------------------------
twin_catalog() {
	reset_catalog
	mkdir -p "$catalog/plugins/kit-dev/skills/run-locally" "$catalog/plugins/kit-dev/skills/work-step" "$catalog/plugins/kit-testing/skills/own-thing"
	touch "$catalog/plugins/kit-dev/skills/run-locally/SKILL.md" "$catalog/plugins/kit-dev/skills/work-step/SKILL.md" "$catalog/plugins/kit-testing/skills/own-thing/SKILL.md"
}
mkdir -p "$repo/.claude/skills/run-locally" "$repo/.claude/skills/own-thing" "$repo/.claude/skills/work-step"
touch "$repo/.claude/skills/run-locally/SKILL.md" "$repo/.claude/skills/own-thing/SKILL.md"   # work-step: a directory with no skill in it
twins() { twin_catalog; "$script" --offline "$@"; }
t  "a local skill with an enabled kit skill's name is listed" 0 '^  \.claude/skills/run-locally/   \(kit-dev:run-locally\)$' twins
t  "…with what to do about it, and whose call it is" 0 "With the user.s go-ahead: move the repo facts each one holds into the profile, then\$" twins
t  "…as a note: the exit code is still 0"             0 'ok \(cache\)'          twins
tn "…a name shared with a plugin that isn't enabled isn't" 0 'own-thing'        twins
tn "…nor a local directory with no SKILL.md"          0 'skills/work-step'      twins
tn "…and --tsv stays rows only"                       0 'Local skills'          twins --tsv
rm -rf "$repo/.claude/skills"
tn "no local skills: nothing is said"                 0 'Local skills'          twins

# --- the rules that make Claude Code ask before a push -------------------------------------------------
# asking <project settings' permissions> [<local settings' permissions>]: the report, with those rules.
plugins_on='"enabledPlugins": {"kit-dev@agent-skills-kit": true, "kit-ci@agent-skills-kit": true}'
asking() {
	local rc=0
	fresh
	printf '{%s, "permissions": %s}\n' "$plugins_on" "$1" >"$repo/.claude/settings.json"
	[ -z "${2:-}" ] || printf '{"permissions": %s}\n' "$2" >"$repo/.claude/settings.local.json"
	"$script" --offline || rc=$?
	rm -f "$repo/.claude/settings.local.json"
	return "$rc"
}
git_rules='"Bash(git push *)", "Bash(git -C * push)", "Bash(git -C * push *)"'
gh_rules='"Bash(gh pr create *)", "Bash(gh pr edit *)", "Bash(gh pr merge *)", "Bash(gh pr close *)", "Bash(gh workflow run *)"'
t  "no ask rules: the note says where to add them"    0 '^With the user.s go-ahead, add to permissions\.ask in \.claude/settings\.json:$' asking '{}'
t  "…naming a rule as the settings file writes it"    0 '^  "Bash\(git push \*\)",$' asking '{}'
t  "…and the last one with no comma"                  0 '^  "Bash\(gh workflow run \*\)"$' asking '{}'
t  "…as a note: the exit code is still 0"             0 'match the CACHED catalog' asking '{}'
tn "…and --tsv stays rows only"                       0 'permissions'           check --offline --tsv
tn "every rule there: nothing is said"                0 'permissions\.ask'      asking "{\"ask\": [$git_rules, $gh_rules]}"
no_plain_push="{\"ask\": [\"Bash(git -C * push)\", \"Bash(git -C * push *)\", $gh_rules]}"
t  "one missing: it is listed"                        0 '^  "Bash\(git push \*\)"$' asking "$no_plain_push"
tn "…and only it"                                     0 'Bash\(gh|Bash\(git -C' asking "$no_plain_push"
t  "git -C <dir> push with nothing after it needs its own rule" 0 '^  "Bash\(git -C \* push\)"$' asking "{\"ask\": [\"Bash(git push *)\", \"Bash(git -C * push *)\", $gh_rules]}"
t  "an allow rule isn't an ask rule"                  0 '^  "Bash\(git push \*\)"' asking "{\"allow\": [$git_rules, $gh_rules]}"
tn "a deny rule counts"                               0 'permissions\.ask'      asking "{\"deny\": [$git_rules], \"ask\": [$gh_rules]}"
tn "a broader rule counts"                            0 'permissions\.ask'      asking '{"ask": ["Bash(git *)", "Bash(gh *)"]}'
tn "…and all of Bash"                                 0 'permissions\.ask'      asking '{"ask": ["Bash"]}'
tn "the older :* form counts"                         0 'Bash\(git push'        asking '{"ask": ["Bash(git push:*)"]}'
t  "a rule for one branch isn't enough"               0 '^  "Bash\(git push \*\)"' asking '{"ask": ["Bash(git push origin x)"]}'
tn "rules split between project and local settings count together" 0 'permissions\.ask' asking "{\"ask\": [$git_rules]}" "{\"ask\": [$gh_rules]}"
t  "a rule for one remote isn't enough"               0 '^  "Bash\(git push \*\)"' asking '{"ask": ["Bash(git push)", "Bash(git push origin *)"]}'
t  "…with git -C too"                                 0 '^  "Bash\(git -C \* push \*\)"' asking '{"ask": ["Bash(git -C * push)", "Bash(git -C * push origin *)"]}'
t  "a rule that misses the bare command isn't enough" 0 '^  "Bash\(git push \*\)"' asking '{"ask": ["Bash(git *push *)"]}'
t  "a * before the older :* form isn't a wildcard"    0 '^  "Bash\(git -C \* push \*\)"' asking '{"ask": ["Bash(git -C * push)", "Bash(git -C * push:*)"]}'
t  "permissions in an unexpected shape: said in the note" 0 "permissions in .*/\.claude/settings\.json isn't in the shape expected" asking '[]'
t  "…and an ask that isn't a list"                    0 "isn't in the shape expected" asking '{"ask": "Bash(git push *)"}'
t  "…even when other settings have every rule"        0 "isn't in the shape expected" asking "{\"ask\": [$git_rules, $gh_rules]}" '[]'
tn "…nothing is said about it otherwise"              0 'shape expected'        asking '{}'
printf '{%s, "permissions": []}\n' "$plugins_on" >"$repo/.claude/settings.json"
t  "…and --tsv still gives its rows"                  0 $'^kit-dev\t'            check --offline --tsv
printf '{%s}\n' "$plugins_on" >"$repo/.claude/settings.json"
echo '{"enabledPlugins": {"kit-dev@agent-skills-kit": false}}' >"$repo/.claude/settings.local.json"
tn "kit-dev not enabled here: no note"                0 'permissions\.ask'      check --offline
rm -f "$repo/.claude/settings.local.json"

# --- the profile check to run next -------------------------------------------------------------------
with_profile_check() { reset_catalog; mkdir -p "$catalog/plugins/kit-dev/skills/project-profile"; touch "$catalog/plugins/kit-dev/skills/project-profile/check-profile.sh"; "$script" --offline "$@"; }
t  "the report ends with the catalog's profile check" 0 "^  bash $catalog/plugins/kit-dev/skills/project-profile/check-profile\\.sh\$" with_profile_check
tn "…not in --tsv"                                    0 'check-profile'         with_profile_check --tsv
last_line() { "$@" | tail -n 1; }
t  "…as its very last line"                           0 '^  bash .*/check-profile\.sh$' last_line with_profile_check
with_check_behind() { reset_catalog; mkdir -p "$catalog/plugins/kit-dev/skills/project-profile"; touch "$catalog/plugins/kit-dev/skills/project-profile/check-profile.sh"; "$script"; }
t  "with steps to fix: still exit 1"                  1 'check-profile\.sh'     with_check_behind
t  "…and the profile check comes after the steps"     0 '^  bash .*/check-profile\.sh$' last_line with_check_behind
with_check_failing() { reset_catalog; mkdir -p "$catalog/plugins/kit-dev/skills/project-profile"; touch "$catalog/plugins/kit-dev/skills/project-profile/check-profile.sh"; REFRESH_FAILS=1 "$script"; }
t  "a failed refresh still names the profile check"   2 '^  bash .*/check-profile\.sh$' with_check_failing
t  "…before the reason it exits 2, which comes last"  0 'a comparison with the cache\.$' last_line with_check_failing
fresh
tn "a catalog without that script: no command is given" 0 'check-profile'       check --offline
echo '{"enabledPlugins": {"kit-dev@agent-skills-kit": false}}' >"$repo/.claude/settings.local.json"
tn "kit-dev not enabled here: no profile check"       0 'check-profile'         with_profile_check
rm -f "$repo/.claude/settings.local.json"

done_testing
