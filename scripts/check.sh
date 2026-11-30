#!/usr/bin/env bash
# Lint the kit: every skill has valid frontmatter, and no skill leaks project facts.
# Usage: scripts/check.sh   (exit 1 on any problem)
set -euo pipefail
cd "$(dirname "$0")/.."

fail=0
err() { echo "✘ $*"; fail=1; }

# Project-specific strings (consuming repo names, product names) that must never appear
# in shared skills. They live in the gitignored .forbidden-terms file (one per line, #
# comments allowed) so the list itself isn't published. Add to it when you onboard a repo.
FORBIDDEN_TERMS=()
if [ -f .forbidden-terms ]; then
	while IFS= read -r line; do
		line=${line%%#*}; line=$(echo "$line" | xargs)
		[ -n "$line" ] && FORBIDDEN_TERMS+=("$line")
	done < .forbidden-terms
else
	echo "⚠ no .forbidden-terms file: skipping the project-name check (see CLAUDE.md)"
fi

for skill in plugins/*/skills/*/SKILL.md .claude/skills/*/SKILL.md; do
	[ -f "$skill" ] || continue
	dir=$(dirname "$skill")
	name=$(basename "$dir")

	head -1 "$skill" | grep -qx -- '---' || err "$skill: missing frontmatter"
	fm=$(awk 'NR==1{next} /^---$/{exit} {print}' "$skill")
	grep -qx "name: $name" <<<"$fm" || err "$skill: frontmatter name must be '$name'"
	desc=$(sed -n 's/^description: //p' <<<"$fm")
	[ -n "$desc" ] || err "$skill: missing description"
	[ ${#desc} -le 1024 ] || err "$skill: description is ${#desc} chars (max 1024)"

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
	name=$(basename "$agent" .md)
	head -1 "$agent" | grep -qx -- '---' || { err "$agent: missing frontmatter"; continue; }
	fm=$(awk 'NR==1{next} /^---$/{exit} {print}' "$agent")
	grep -qx "name: $name" <<<"$fm" || err "$agent: frontmatter name must be '$name' (no ':')"
	desc=$(sed -n 's/^description: //p' <<<"$fm")
	[ -n "$desc" ] || err "$agent: missing description"
	[ ${#desc} -le 1024 ] || err "$agent: description is ${#desc} chars (max 1024)"
	tools=$(sed -n 's/^tools: //p' <<<"$fm")
	if [ -z "$tools" ]; then
		err "$agent: needs an explicit tools list (omitting it grants every tool)"
	else
		for t in Write Edit MultiEdit NotebookEdit Bash; do
			grep -qwF "$t" <<<"$tools" && err "$agent: tool '$t' breaks the read-only rule for kit agents"
		done
	fi
	for f in hooks mcpServers permissionMode initialPrompt; do
		grep -q "^$f:" <<<"$fm" && err "$agent: '$f' is ignored for plugin agents; remove it"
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
for term in ${FORBIDDEN_TERMS[@]+"${FORBIDDEN_TERMS[@]}"}; do
	# -F: terms are literal strings, not regexes.
	if grep -niwF -- "$term" "${publishable[@]}"; then err "project-specific term '$term' found (above)"; fi
done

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

# ShellCheck every shell script: repo scripts and any script shipped with a skill.
shell_scripts=()
while IFS= read -r -d '' f; do shell_scripts+=("$f"); done \
	< <(find scripts plugins .claude -type f -name '*.sh' -print0 2>/dev/null)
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
