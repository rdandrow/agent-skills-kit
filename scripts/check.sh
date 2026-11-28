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

for skill in plugins/*/skills/*/SKILL.md; do
	dir=$(dirname "$skill")
	name=$(basename "$dir")

	head -1 "$skill" | grep -qx -- '---' || err "$skill: missing frontmatter"
	fm=$(awk 'NR==1{next} /^---$/{exit} {print}' "$skill")
	grep -qx "name: $name" <<<"$fm" || err "$skill: frontmatter name must be '$name'"
	desc=$(sed -n 's/^description: //p' <<<"$fm")
	[ -n "$desc" ] || err "$skill: missing description"
	[ ${#desc} -le 1024 ] || err "$skill: description is ${#desc} chars (max 1024)"

	grep -q 'project-profile' "$skill" || [ "$name" = project-profile ] \
		|| err "$skill: never mentions the project profile"
done

# No machine paths or project names anywhere in shipped plugin content.
if grep -rnE '/Users/|/home/[a-z]|C:\\\\Users' plugins; then err "absolute machine paths found (above)"; fi
for term in ${FORBIDDEN_TERMS[@]+"${FORBIDDEN_TERMS[@]}"}; do
	if grep -rniw -- "$term" plugins; then err "project-specific term '$term' found (above)"; fi
done

# Plugin manifests must agree with the marketplace.
for manifest in plugins/*/.claude-plugin/plugin.json; do
	p=$(basename "$(dirname "$(dirname "$manifest")")")
	grep -q "\"name\": \"$p\"" "$manifest" || err "$manifest: name must be '$p'"
	grep -q "\"./plugins/$p\"" .claude-plugin/marketplace.json || err "marketplace.json is missing $p"
done

if command -v claude >/dev/null; then
	claude plugin validate . >/dev/null || err "claude plugin validate . failed"
	for p in plugins/*/; do
		claude plugin validate "$p" >/dev/null || err "claude plugin validate $p failed"
	done
fi

[ $fail -eq 0 ] && echo "✔ kit checks passed"
exit $fail
