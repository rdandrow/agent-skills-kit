#!/usr/bin/env bash
# Report whether this repo's enabled agent-skills-kit plugins are installed for it, and
# whether each install is behind the marketplace catalog.
#
# Usage (from anywhere inside the repo, including a subdirectory):
#   check-installs.sh            # refresh the cached catalog from its source
#                                #   (claude plugin marketplace update), then compare
#   check-installs.sh --offline  # compare with the cached catalog as it is; changes nothing
#   check-installs.sh --tsv      # the same check, as TAB-separated rows for scripts:
#                                #   <plugin> <installed version or -> <catalog> <status> <action> <catalog state>
#                                # status: ok, BEHIND, MISSING, MAIN-ONLY, or NO-CATALOG
#                                # (always "ok", never "ok (cache)": the last column
#                                # says refreshed, cache, or refresh-failed); action:
#                                # "update <scope>", "install", or "-" for a status a
#                                # person has to look at (MAIN-ONLY, NO-CATALOG); no
#                                # other output on stdout (refresh messages: stderr)
#   (--refresh is accepted too: it's the default; --tsv combines with either)
#
# The report for people (not --tsv) also prints, when there's something to say:
#   - for each plugin that is BEHIND, the path of its CHANGELOG.md in the catalog and
#     its entries above the installed version, up to the catalog's: what changed, and
#     what this repo has to do. A changelog with no entry in that range, or one
#     that can't be read, gets a line saying so, and its path still shows
#   - each local skill (.claude/skills/<name>/) that has the name of a skill in an
#     enabled kit plugin: both load. A note; it doesn't change the exit code.
#   - when kit-dev is enabled, each permissions.ask rule the settings lack for a command
#     that pushes, changes a PR, or runs a workflow (ASK_RULES, below, is the one list).
#     A note too: work-step asks before a push or a new PR, but only in a session that
#     loaded it. Permissions in an unexpected shape are said here, and change nothing else.
#   - the command that checks the profile against the catalog's template
#     (check-profile.sh, next to this script there), when kit-dev is enabled
#
# The refresh is the default because the cached catalog is usually what's stale: one
# check without it reported "ok" for 18 installs across four repos while every one was
# several releases behind. With --offline, "ok" only means "matches the catalog as of
# its last refresh", and the status column says so ("ok (cache)").
#
# It reads: the enabledPlugins and permissions in ~/.claude/settings.json, the repo's
# .claude/settings.json, and .claude/settings.local.json (for enabledPlugins later ones
# win; permission rules add up); the installs in ~/.claude/plugins/installed_plugins.json; and the catalog that
# ~/.claude/plugins/known_marketplaces.json points to. These are Claude Code's internal
# files: if their shape isn't what this script expects, it says so and exits 2 instead
# of guessing (except permissions, which only feed a note).
#
# Exit: 0 every enabled plugin is installed and current, 1 something is missing or
# behind (the output says what to run), 2 the check itself couldn't run, or the
# catalog refresh failed (the report still prints, compared with the cache).
set -euo pipefail

refresh=1 asked="" tsv=0
for arg in "$@"; do
	case "$arg" in
		--refresh) want=1 ;;
		--offline) want=0 ;;
		--tsv) tsv=1; continue ;;
		*) echo "usage: check-installs.sh [--offline] [--tsv]" >&2; exit 2 ;;
	esac
	[ -z "$asked" ] || [ "$asked" = "$want" ] \
		|| { echo "check-installs: --refresh and --offline contradict each other" >&2; exit 2; }
	asked=$want refresh=$want
done

command -v python3 >/dev/null || { echo "check-installs: needs python3" >&2; exit 2; }
root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "check-installs: run it inside a git repo" >&2; exit 2; }
# The main checkout, if this is a linked worktree (otherwise the same as root).
main=$root
common=$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
case "$common" in */.git) main=${common%/.git} ;; esac

# Refresh state passed to the report: on, off (--offline), or failed. A failed refresh
# doesn't stop here: the report still runs (so "no kit plugins enabled" and "no local
# catalog" get their own answers), labels what it compared as cached, and exits 2.
state=off
if [ "$refresh" -eq 1 ]; then
	state=on
	if ! command -v claude >/dev/null; then
		echo "check-installs: refreshing the catalog needs the claude CLI" >&2
		state=failed
	elif ! claude plugin marketplace update agent-skills-kit >&2; then
		echo "check-installs: the catalog refresh failed (above)" >&2
		state=failed
	fi
fi

exec python3 - "$root" "$main" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" "$state" "$tsv" <<'PY'
import json, os, re, sys

root, main, config, refresh_state = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
tsv = sys.argv[5] == "1"
refreshed = refresh_state == "on"
real = os.path.realpath
MARKET = "agent-skills-kit"

# The permissions.ask rules that make Claude Code ask before work leaves the checkout,
# each with the command it's for. Checked on CLI 2.1.332: a rule's only wildcard, at its
# end after a space, also matches the command with nothing after it ("git push *" and a
# bare "git push"); with a second wildcard it doesn't, so "git -C <dir> push" needs two
# rules. The CLI splits "a && git push" itself.
ASK_RULES = [
    ("Bash(git push *)", "git push"),
    ("Bash(git -C * push)", "git -C dir push"),
    ("Bash(git -C * push *)", "git -C dir push"),
    ("Bash(gh pr create *)", "gh pr create"),
    ("Bash(gh pr edit *)", "gh pr edit"),
    ("Bash(gh pr merge *)", "gh pr merge"),
    ("Bash(gh pr close *)", "gh pr close"),
    ("Bash(gh workflow run *)", "gh workflow run"),
]

def rule_covers(rule, command):
    # Whether a settings rule matches a Bash command, as the CLI reads it.
    if rule == "Bash":
        return True
    m = re.fullmatch(r"Bash\((.*)\)", rule, re.S)
    if not m:
        return False
    pattern = m.group(1)
    if pattern.endswith(":*"):
        # The older form is a literal prefix: a * before it isn't a wildcard.
        return command == pattern[:-2] or command.startswith(pattern[:-2] + " ")
    if pattern.endswith(" *") and command == pattern[:-2]:
        return True
    return re.fullmatch(".*".join(map(re.escape, pattern.split("*"))), command, re.S) is not None

def lacks(rule, command, have):
    # Whether some form of the command that this rule covers is covered by none of the
    # repo's. The made-up argument is one a narrower rule ("git push origin *") misses.
    forms = [command, command + " zz"]
    return any(rule_covers(rule, f) and not any(rule_covers(r, f) for r in have) for f in forms)

def bail(msg):
    print(f"check-installs: {msg}", file=sys.stderr)
    sys.exit(2)

def load(path, what):
    try:
        with open(path) as f:
            return json.load(f)
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as e:
        bail(f"can't read {what} ({path}): {e}")

def obj(value, what):
    if value is None:
        return {}
    if not isinstance(value, dict):
        bail(f"{what} has an unexpected shape; check /plugin instead")
    return value

try:
    # Enabled plugins: user, then project, then local settings; later ones win, and a
    # `false` turns a plugin off.
    state, asks, odd = {}, [], []
    for path in (os.path.join(config, "settings.json"),
                 os.path.join(root, ".claude", "settings.json"),
                 os.path.join(root, ".claude", "settings.local.json")):
        s = obj(load(path, "settings"), path)
        for k, v in obj(s.get("enabledPlugins"), f"enabledPlugins in {path}").items():
            if k.endswith("@" + MARKET):
                state[k.split("@")[0]] = bool(v)
        # Rules from every settings level apply together; a deny is stricter than an ask.
        # They only feed a note, so a shape this doesn't expect is said there, not fatal.
        permissions = s.get("permissions", {})
        for kind in ("ask", "deny"):
            rules = permissions.get(kind, []) if isinstance(permissions, dict) else None
            if isinstance(rules, list):
                asks += [r for r in rules if isinstance(r, str)]
            elif path not in odd:
                odd.append(path)
    enabled = sorted(k for k, v in state.items() if v)
    if not enabled:
        if not tsv:
            print(f"No {MARKET} plugins are enabled for {root}.")
        sys.exit(0)

    installed = obj(load(os.path.join(config, "plugins", "installed_plugins.json"),
                         "installed plugins"), "installed_plugins.json")
    plugins = obj(installed.get("plugins"), "installed_plugins.json")

    markets = obj(load(os.path.join(config, "plugins", "known_marketplaces.json"),
                       "known marketplaces"), "known_marketplaces.json")
    market = obj(markets.get(MARKET), f"the {MARKET} entry in known_marketplaces.json")
    catalog_dir = market.get("installLocation")
    if not catalog_dir or not os.path.isdir(catalog_dir):
        bail(f"no local catalog for {MARKET} (installLocation: {catalog_dir!r}). "
             f"Run: claude plugin marketplace add rdandrow/{MARKET}")

    def catalog_version(name):
        m = obj(load(os.path.join(catalog_dir, "plugins", name, ".claude-plugin", "plugin.json"),
                     f"{name}'s plugin.json"), f"{name}'s plugin.json")
        return m.get("version")

    def key(v):
        return tuple(int(p) if p.isdigit() else 0 for p in str(v or "0").split("."))

    here_paths = {real(root)}
    main_path = real(main)
    rows, fixes, actions, changelogs = [], [], [], []
    for name in enabled:
        entries = plugins.get(f"{name}@{MARKET}", [])
        if not isinstance(entries, list) or not all(isinstance(e, dict) for e in entries):
            bail(f"installed_plugins.json entry for {name} has an unexpected shape")
        def at(paths):
            return [e for e in entries if e.get("projectPath") and real(e["projectPath"]) in paths]
        here = at(here_paths)
        user = [e for e in entries if e.get("scope") == "user"]
        main_only = at({main_path}) if main_path not in here_paths else []
        latest = catalog_version(name)
        use = (here or user or [None])[0]
        if use is None and main_only:
            # Unverified whether Claude Code applies the main checkout's install to a
            # linked worktree, so don't call it ok.
            status, have = "MAIN-ONLY", f"{main_only[0].get('version', '?')} (main checkout)"
            fixes.append(f"claude plugin install {name}@{MARKET} --scope project   "
                         f"# from this worktree, if its skills are missing")
            action = "-"  # only if its skills are missing: a person decides
        elif use is None:
            status, have = "MISSING", "-"
            fixes.append(f"claude plugin install {name}@{MARKET} --scope project")
            action = "install"
        else:
            scope = use.get("scope", "project")
            have = f"{use.get('version', '?')} ({scope})"
            if not latest:
                status = "NO-CATALOG"
                fixes.append(f"# {name} isn't in the catalog at {catalog_dir}: renamed or removed?")
                action = "-"
            elif key(use.get("version")) < key(latest):
                status = "BEHIND"
                fixes.append(f"claude plugin update {name}@{MARKET} --scope {scope}")
                action = f"update {scope}"
                log = os.path.join(catalog_dir, "plugins", name, "CHANGELOG.md")
                if os.path.isfile(log):
                    changelogs.append((name, use.get("version", "?"), latest, log))
            else:
                status = "ok" if refreshed else "ok (cache)"
                action = "-"
        rows.append((name, have, latest or "?", status))
        actions.append(action)

    # Local skills with the name of a skill in an enabled kit plugin.
    def skill_names(directory):
        try:
            return {d for d in os.listdir(directory)
                    if os.path.isfile(os.path.join(directory, d, "SKILL.md"))}
        except OSError:
            return set()
    local = skill_names(os.path.join(root, ".claude", "skills"))
    twins = sorted((skill, name) for name in enabled
                   for skill in skill_names(os.path.join(catalog_dir, "plugins", name, "skills")) & local)
except (AttributeError, TypeError, KeyError) as e:
    bail(f"Claude Code's plugin files have an unexpected shape ({e}); check /plugin instead")

if tsv:
    for (name, have, latest, status), action in zip(rows, actions):
        state = {"on": "refreshed", "off": "cache", "failed": "refresh-failed"}[refresh_state]
        print("\t".join((name, have.split(" ")[0] if status != "MAIN-ONLY" else "-", latest,
                         "ok" if status.startswith("ok") else status, action, state)))
    if refresh_state == "failed":
        sys.exit(2)
    sys.exit(1 if fixes else 0)

print(f"Repo: {root}")
note = {"on": ", just now", "off": "; NOT refreshed now (--offline)",
        "failed": "; the refresh just FAILED, so this is the cached copy"}[refresh_state]
print(f"Catalog: {catalog_dir} (refreshed {market.get('lastUpdated', 'unknown')}{note}; "
      f"auto-update {'on' if market.get('autoUpdate') else 'off'})")
print()
print(f"{'plugin':<14} {'installed':<24} {'catalog':<9} status")
for name, have, latest, status in rows:
    print(f"{name:<14} {have:<24} {latest:<9} {status}")

if twins:
    print()
    print("Local skills with the name of an enabled kit skill (both load):")
    for skill, name in twins:
        print(f"  .claude/skills/{skill}/   ({name}:{skill})")
    print("  With the user's go-ahead: move the repo facts each one holds into the profile, then")
    print("  delete it; if it holds a workflow only this repo has, give it another name instead.")
unasked = [rule for rule, command in ASK_RULES if lacks(rule, command, asks)]
if "kit-dev" in enabled and (unasked or odd):
    print()
if "kit-dev" in enabled and unasked:
    print("Commands that push, change a PR, or run a workflow, which Claude Code may run here")
    print("without asking (kit-dev:work-step asks before a push or a new PR, if it's loaded).")
    print("With the user's go-ahead, add to permissions.ask in .claude/settings.json:")
    print(",\n".join(f"  {json.dumps(rule)}" for rule in unasked))
if "kit-dev" in enabled:
    for path in odd:
        print(f"  (permissions in {path} isn't in the shape expected, so its rules may not be counted)")
def entries_between(log, have, latest):
    # The "## <version>" entries above `have`, up to `latest`, as the file has them
    # (newest first). An entry above the catalog's version isn't released yet.
    out, on = [], False
    try:
        with open(log, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                m = re.match(r"## (\d+\.\d+\.\d+)(\s|$)", line)
                if m:
                    on = key(have) < key(m.group(1)) <= key(latest)
                if on:
                    out.append(line.rstrip("\n"))
    except OSError:
        return None
    while out and not out[-1].strip():
        out.pop()
    return out

if changelogs:
    print()
    print("What changed (read each entry before updating: one may ask something of this repo):")
    for name, have, latest, log in changelogs:
        print(f"  {name} {have} → {latest}: {log}")
        entries = entries_between(log, have, latest)
        if entries is None:
            print("      (couldn't read that file: open it yourself before updating)")
        elif entries:
            for line in entries:
                print(f"      {line}".rstrip())
        else:
            print(f"      (no entry above {have}, up to {latest}, in that file: read it)")
profile_check = os.path.join(catalog_dir, "plugins", "kit-dev", "skills", "project-profile", "check-profile.sh")

def then_check_profile():
    # The report's last lines, whatever came before: the next thing to run.
    if "kit-dev" in enabled and os.path.isfile(profile_check):
        print()
        print("Then check the profile against this catalog's template (a release can add a line):")
        print(f"  bash {profile_check}")

def failed_refresh():
    if refresh_state == "failed":
        print()
        print("The catalog couldn't be refreshed, so these statuses come from the cached copy.")
        print("Fix the refresh (network, the claude CLI), or rerun with --offline to accept")
        print("a comparison with the cache.")
        sys.exit(2)

if fixes:
    print()
    print("To fix, from the repo root:")
    if not refreshed:
        print(f"  0. Refresh the catalog first (or rerun without --offline): "
              f"claude plugin marketplace update {MARKET}")
    print("  1. Copy .claude/settings.json (and settings.local.json, if any) somewhere safe:")
    print("     installs can reorder them.")
    print("  2. Run:")
    for f in fixes:
        print(f"       {f}")
    print("     ('update' can wrongly say \"already at the latest version\" for a plugin")
    print("     that isn't installed here; MISSING plugins need 'install'.)")
    print("  3. If their content is unchanged, copy the originals back.")
    print("  4. Rerun this check, then /reload-plugins in open sessions.")
    then_check_profile()
    failed_refresh()
    sys.exit(1)
if refresh_state == "failed":
    then_check_profile()
    failed_refresh()
print()
if refreshed:
    print("All enabled kit plugins are installed and match the freshly refreshed catalog.")
else:
    print("All enabled kit plugins match the CACHED catalog, which may be stale (--offline);")
    print("rerun without --offline to compare with the latest release.")
then_check_profile()
PY
