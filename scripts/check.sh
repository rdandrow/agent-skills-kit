#!/usr/bin/env bash
# Lint the kit: every skill has valid frontmatter, and no skill leaks project facts.
# Usage: scripts/check.sh   (exit 1 on any problem)
set -euo pipefail
cd "$(dirname "$0")/.."

fail=0
err() { echo "✘ $*"; fail=1; }

# Frontmatter shared by skills and agents: present, `name` matches, and a description
# under the 1024-character limit. Sets $fm for the caller's extra checks.
check_frontmatter() { # <file> <expected name>
	fm=""
	head -1 "$1" | grep -qx -- '---' || { err "$1: missing frontmatter"; return 1; }
	fm=$(awk 'NR==1{next} /^---$/{exit} {print}' "$1")
	grep -qx "name: $2" <<<"$fm" || err "$1: frontmatter name must be '$2'"
	desc=$(sed -n 's/^description: //p' <<<"$fm")
	[ -n "$desc" ] || err "$1: missing description"
	[ ${#desc} -le 1024 ] || err "$1: description is ${#desc} chars (max 1024)"
	return 0
}

for skill in plugins/*/skills/*/SKILL.md .claude/skills/*/SKILL.md; do
	[ -f "$skill" ] || continue
	name=$(basename "$(dirname "$skill")")
	check_frontmatter "$skill" "$name" || continue

	# Plugin skills run in consuming repos, so they must read the project profile.
	case "$skill" in plugins/*)
		grep -q 'project-profile' "$skill" || [ "$name" = project-profile ] \
			|| err "$skill: never mentions the project profile" ;;
	esac
done

# Plugin agents (plugins/*/agents/*.md). Kit agents are read-only by design: the
# delegating skill verifies their reports and makes every change itself. Plugin agents
# ignore hooks, mcpServers, permissionMode, and initialPrompt, so those are errors here
# rather than silent no-ops.
for agent in plugins/*/agents/*.md; do
	[ -f "$agent" ] || continue
	check_frontmatter "$agent" "$(basename "$agent" .md)" || continue
	tools=$(sed -n 's/^tools: //p' <<<"$fm")
	if [ -z "$tools" ]; then
		err "$agent: needs an explicit tools list (omitting it grants every tool)"
	else
		# Allow-list, not a deny-list: any other tool (Bash, Write, Agent/Task, which can
		# start a writing sub-agent, MCP tools, "*") could change something.
		IFS=',' read -ra tool_list <<<"$tools"
		for t in "${tool_list[@]}"; do
			t=$(echo "$t" | xargs)
			case "$t" in Read | Grep | Glob | WebFetch | WebSearch) ;;
				*) err "$agent: tool '$t' isn't on the read-only allow-list (Read, Grep, Glob, WebFetch, WebSearch)" ;;
			esac
		done
	fi
	for f in hooks mcpServers permissionMode initialPrompt; do
		if grep -q "^$f:" <<<"$fm"; then err "$agent: '$f' is ignored for plugin agents; remove it"; fi
	done
	grep -q 'project-profile' "$agent" || err "$agent: never mentions the project profile"
done

# The profile contract (see scripts/skill-contract.awk): profile references resolve to
# template.md, every section a skill uses is named in its opening, and cross-plugin
# skill references are namespaced and exist.
plugin_skills=()
for skill in plugins/*/skills/*/SKILL.md plugins/*/agents/*.md; do [ -f "$skill" ] && plugin_skills+=("$skill"); done
if [ ${#plugin_skills[@]} -gt 0 ]; then
	awk -f scripts/skill-contract.awk \
		plugins/kit-dev/skills/project-profile/template.md "${plugin_skills[@]}" \
		|| err "profile contract problems (above)"
fi

# No machine paths or project names in anything git would publish (tracked files plus
# new files that aren't ignored). This script is skipped for the path check because the
# pattern itself matches.
publishable=()
# -z: NUL-separated, unquoted paths, so names with spaces or non-ASCII characters are
# still checked.
while IFS= read -r -d '' f; do
	if [ -f "$f" ]; then publishable+=("$f"); else err "can't read listed file: $f"; fi
done < <(git ls-files -z -co --exclude-standard)
if grep -nE '/Users/|/home/[a-z]|C:\\\\Users' "${publishable[@]}" | grep -v '^scripts/check.sh:'; then
	err "absolute machine paths found (above)"
fi
# Project-specific strings (consuming repo names, product names) must never appear in
# anything published: file contents or file names. They live in the gitignored
# .forbidden-terms file, read by scripts/scan-terms.sh (from the main clone, so linked
# worktrees work too). Locally a missing file is an error (fail closed). GitHub Actions
# has no copy, so only there is the check skipped; a local `CI=1` doesn't skip it.
if [ -f "$(scripts/scan-terms.sh --terms-path)" ] || [ -z "${GITHUB_ACTIONS:-}" ]; then
	rc=0
	scripts/scan-terms.sh "${publishable[@]}" || rc=$?
	if [ $rc -eq 0 ]; then
		printf '%s\n' "${publishable[@]}" | scripts/scan-terms.sh - --label "file name" || rc=$?
	fi
	case $rc in
		0) ;;
		1) err "project-specific terms found (above)" ;;
		*) err "the project-name scan couldn't run (above)" ;;
	esac
else
	echo "ℹ GitHub Actions has no .forbidden-terms: the project-name check runs locally and in the pre-push hook"
fi

# Plugin manifests must agree with the marketplace.
for manifest in plugins/*/.claude-plugin/plugin.json; do
	p=$(basename "$(dirname "$(dirname "$manifest")")")
	grep -q "\"name\": \"$p\"" "$manifest" || err "$manifest: name must be '$p'"
	grep -q "\"./plugins/$p\"" .claude-plugin/marketplace.json || err "marketplace.json is missing $p"
done

# External tools. Locally a missing tool is a warning; in CI ($CI is set) it's an
# error, so a broken install can't turn the required check green.
need_tool() {
	if [ -n "${CI:-}" ]; then err "$1 not found; CI must run this check"; else echo "⚠ $1 not found: skipping $2"; fi
}

# ShellCheck every shell script: repo scripts, git hooks (no extension), and any script
# shipped with a skill.
shell_scripts=()
while IFS= read -r -d '' f; do shell_scripts+=("$f"); done \
	< <(find scripts plugins .claude -type f \( -name '*.sh' -o -path 'scripts/hooks/*' \) -print0 2>/dev/null)
if [ ${#shell_scripts[@]} -gt 0 ]; then
	if command -v shellcheck >/dev/null; then
		shellcheck "${shell_scripts[@]}" || err "shellcheck found problems (above)"
	else
		need_tool shellcheck "ShellCheck on ${#shell_scripts[@]} scripts"
	fi
fi

# Plugin validation. Prefer the CLI pinned in package.json (installed by `npm ci`)
# so local and CI runs use the same version.
claude_bin=$(command -v node_modules/.bin/claude || command -v claude || true)
if [ -n "$claude_bin" ]; then
	for target in . plugins/*/; do
		if ! out=$("$claude_bin" plugin validate "$target" 2>&1); then
			echo "$out"
			err "claude plugin validate $target failed (output above)"
		fi
	done
else
	need_tool claude "claude plugin validate"
fi

[ $fail -eq 0 ] && echo "✔ kit checks passed"
exit $fail
