#!/usr/bin/env bash
# Report whether this repo's enabled agent-skills-kit plugins are installed for it, and
# whether each install is behind the locally cached marketplace catalog.
#
# Usage (from anywhere inside the repo, including a subdirectory):
#   check-installs.sh
#
# It reads, without changing anything:
#   - the repo's .claude/settings.json (enabledPlugins)
#   - ~/.claude/plugins/installed_plugins.json (installs per project path, plus user scope)
#   - ~/.claude/plugins/known_marketplaces.json (where the catalog is cached, and when it
#     was last refreshed) and each plugin's plugin.json in that catalog
# These are Claude Code's internal files. If their shape changes, the script says so
# instead of guessing.
#
# Exit: 0 every enabled plugin is installed and current, 1 something is missing or
# behind (the output says what to run), 2 the check itself couldn't run.
set -euo pipefail

command -v python3 >/dev/null || { echo "check-installs: needs python3" >&2; exit 2; }
root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "check-installs: run it inside a git repo" >&2; exit 2; }
# In a linked worktree, an install may be recorded for the worktree's path or for the
# main checkout's, so accept either.
main=$root
common=$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
case "$common" in */.git) main=${common%/.git} ;; esac

exec python3 - "$root" "$main" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" <<'PY'
import json, os, sys

root, main, config = sys.argv[1], sys.argv[2], sys.argv[3]
real = os.path.realpath
MARKET = "agent-skills-kit"

def load(path, what):
    try:
        with open(path) as f:
            return json.load(f)
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as e:
        print(f"check-installs: can't read {what} ({path}): {e}", file=sys.stderr)
        sys.exit(2)

settings = load(os.path.join(root, ".claude", "settings.json"), "the repo's settings") or {}
enabled = sorted(k.split("@")[0] for k, v in (settings.get("enabledPlugins") or {}).items()
                 if v and k.endswith("@" + MARKET))
if not enabled:
    print(f"No {MARKET} plugins are enabled in {root}/.claude/settings.json.")
    sys.exit(0)

installed = load(os.path.join(config, "plugins", "installed_plugins.json"), "installed plugins") or {}
plugins = installed.get("plugins", {}) if isinstance(installed, dict) else None
if not isinstance(plugins, dict):
    print("check-installs: installed_plugins.json has an unexpected shape; check /plugin instead", file=sys.stderr)
    sys.exit(2)

markets = load(os.path.join(config, "plugins", "known_marketplaces.json"), "known marketplaces") or {}
market = markets.get(MARKET) or {}
catalog_dir = market.get("installLocation")

def catalog_version(name):
    if not catalog_dir:
        return None
    m = load(os.path.join(catalog_dir, "plugins", name, ".claude-plugin", "plugin.json"), f"{name}'s plugin.json")
    return (m or {}).get("version")

def key(v):
    return tuple(int(p) if p.isdigit() else 0 for p in (v or "0").split("."))

problems = 0
print(f"Repo: {root}")
print(f"Catalog: {catalog_dir or 'not found'} (refreshed {market.get('lastUpdated', 'unknown')}, "
      f"auto-update {'on' if market.get('autoUpdate') else 'off'})")
print()
print(f"{'plugin':<14} {'installed':<22} {'catalog':<9} status")
for name in enabled:
    entries = plugins.get(f"{name}@{MARKET}", [])
    paths = {real(root), real(main)}
    here = [e for e in entries if e.get("projectPath") and real(e["projectPath"]) in paths]
    user = [e for e in entries if e.get("scope") == "user"]
    use = here or user
    latest = catalog_version(name)
    if not use:
        status, have = "MISSING", "-"
        problems += 1
    else:
        e = use[0]
        have = f"{e.get('version', '?')} ({e.get('scope', '?')})"
        if latest and key(e.get("version")) < key(latest):
            status = "BEHIND"
            problems += 1
        else:
            status = "ok"
    print(f"{name:<14} {have:<22} {latest or '?':<9} {status}")

if problems:
    print()
    print("To fix, from the repo root:")
    print(f"  1. Refresh the catalog first: claude plugin marketplace update {MARKET}")
    print(f"  2. Copy .claude/settings.json somewhere safe (installs can reorder it).")
    print(f"  3. BEHIND:  claude plugin update <plugin>@{MARKET} --scope project")
    print(f"     MISSING: claude plugin install <plugin>@{MARKET} --scope project")
    print(f"     (For a missing plugin, 'update' can wrongly say it's already the latest.)")
    print(f"  4. If settings.json's content is unchanged, copy the original back.")
    print(f"  5. Rerun this check, then /reload-plugins in open sessions.")
    sys.exit(1)
print()
print("All enabled kit plugins are installed and match the cached catalog.")
print(f"(The catalog itself is only as new as its last refresh: claude plugin marketplace update {MARKET})")
PY
