#!/usr/bin/env bash
# Lint the kit: every skill has valid frontmatter, and no skill leaks project facts.
# Usage: scripts/check.sh [--fast]   (exit 1 on any problem, 2 on a bad argument)
#
# --fast leaves out the script tests (scripts/tests/), which are most of the time the
# full check takes: everything else runs, in seconds. The pre-commit hook
# (scripts/hooks/pre-commit) runs it, so a commit is checked before it exists and not
# first at the push. It isn't the gate: the pre-push hook and CI run the whole check,
# and --fast is an error where CI is set. Its last line says what it left out.
set -euo pipefail
cd "$(dirname "$0")/.."

fast=0
for arg in "$@"; do
	case "$arg" in
		--fast) fast=1 ;;
		*) echo "usage: check.sh [--fast]" >&2; exit 2 ;;
	esac
done

fail=0
err() { echo "✘ $*"; fail=1; }

# Frontmatter shared by skills and agents: present, `name` matches, and a description
# under the 1024-character limit, written on one line as plain YAML. Sets $fm for the
# caller's extra checks.
check_frontmatter() { # <file> <expected name>
	fm=""
	head -1 "$1" | grep -qx -- '---' || { err "$1: missing frontmatter"; return 1; }
	fm=$(awk 'NR==1{next} /^---$/{exit} {print}' "$1")
	grep -qx "name: $2" <<<"$fm" || err "$1: frontmatter name must be '$2'"
	desc=$(sed -n 's/^description: //p' <<<"$fm")
	[[ $desc =~ [^[:space:]] ]] || err "$1: missing description"
	[ ${#desc} -le 1024 ] || err "$1: description is ${#desc} chars (max 1024)"
	# One line each: the length limit above and the budget below read only the text
	# after "description: ", so a block scalar (">-", "|") or a value continued on the
	# next lines would be counted as almost nothing.
	awk '
		/^(description|when_to_use):/ { key = 1; next }
		key && /^[ \t]+[^ \t]/ { bad = 1 }
		{ key = 0 }
		END { exit bad }' <<<"$fm" \
		|| err "$1: description (and when_to_use) must each be on one line: a block scalar or a continued value isn't counted by the length limit or the budget"
	# Plain YAML: Claude Code reads an unquoted value with ": " in it, but a strict
	# parser (Ruby's) refuses the whole frontmatter, and " #" starts a comment that
	# cuts the value short (a tab counts as the space in both). A leading quote or other indicator is YAML syntax, not
	# text: reword rather than wrap the value in quotes, which the budget would count.
	# A value of one word can be a number, a boolean, a date, or null to YAML ("true",
	# "~", "123"), and no description is one word. The awk output is captured first: a
	# loop fed by a process substitution would never see awk fail, and the check
	# would pass. The key takes one space after its colon: with none a strict parser
	# refuses the frontmatter, and with a tab the budget below counts nothing. An
	# empty when_to_use is null. Not caught: a value that starts with a date and a
	# time ("2026-12-13 10:30:00"), which YAML reads as a timestamp.
	local key kind why plain
	plain=$(awk -v q="'" '
		/^(description|when_to_use):/ {
			k = $1; sub(/:.*$/, "", k)
			v = $0; sub(/^[a-z_]+:[ \t]*/, "", v); sub(/[ \t]+$/, "", v)
			c = substr(v, 1, 1); why = ""; kind = "reword"
			if (v == "") { if (k == "description") next; kind = "-"; why = "it is empty, which YAML reads as null: remove the line" }
			else if ($0 !~ /^[a-z_]+: /) { kind = "-"; why = "its key is not followed by a space: the budget counts nothing for the line, and with no blank at all a strict YAML parser refuses the whole frontmatter" }
			else if (v ~ /:[ \t]/) why = "it holds a colon followed by a space or tab, which makes a strict YAML parser refuse the whole frontmatter"
			else if (v ~ /[ \t]#/) why = "it holds a # after a space or tab, which starts a comment and cuts the value short"
			else if (v ~ /:$/) why = "it ends with a colon, which makes a strict YAML parser refuse the whole frontmatter"
			else if (index("[]{},:>|*&!%@`#\"" q, c)) why = "its first character, " c ", is YAML syntax"
			else if (index("-?", c) && (length(v) == 1 || substr(v, 2, 1) ~ /[ \t]/)) why = "its first character, " c ", is YAML syntax"
			else if (v !~ /[ \t]/) why = "it is one word, which YAML can read as a number, a boolean, a date, or null instead of text"
			if (why != "") printf "%s\t%s\t%s\n", k, kind, why
		}' <<<"$fm") || { err "$1: the plain-YAML check couldn't run (awk failed)"; return 0; }
	while IFS='	' read -r key kind why; do
		[ -n "$key" ] || continue
		[ "$kind" = reword ] && why="$why. Reword it; don't wrap it in quotes"
		err "$1: $key isn't plain YAML: $why"
	done <<<"$plain"
	return 0
}

for skill in plugins/*/skills/*/SKILL.md .claude/skills/*/SKILL.md; do
	[ -f "$skill" ] || continue
	name=$(basename "$(dirname "$skill")")
	check_frontmatter "$skill" "$name" || continue

	# CLAUDE.md rule 6: keep a SKILL.md under ~250 lines. A warning, not an error: the
	# limit is a judgment call, but it shouldn't pass unnoticed.
	lines=$(($(wc -l <"$skill")))
	if [ "$lines" -gt 250 ]; then
		echo "⚠ $skill is $lines lines (rule 6: keep it under ~250; move reference material into a file next to it)"
		# On GitHub Actions, also annotate the run, so a green check still shows it.
		[ -z "${GITHUB_ACTIONS:-}" ] || echo "::warning file=$skill::$lines lines; rule 6 asks for under ~250"
	fi

done
# (That plugin skills read the profile, and say what to do without one, is checked by
# scripts/skill-contract.awk below.)

# Agents: the kit's (plugins/*/agents/*.md) and this repo's own (.claude/agents/*.md).
# Both are read-only by design: the
# delegating skill verifies their reports and makes every change itself. Plugin agents
# ignore hooks, mcpServers, permissionMode, and initialPrompt, so those are errors here
# rather than silent no-ops.
for agent in plugins/*/agents/*.md .claude/agents/*.md; do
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
		if grep -q "^$f:" <<<"$fm"; then
			case "$agent" in
				plugins/*) err "$agent: '$f' is ignored for plugin agents; remove it" ;;
				*) err "$agent: '$f' could give this agent powers beyond reading; remove it (this repo's agents are read-only)" ;;
			esac
		fi
	done
	# Plugin agents run in consuming repos, so they must read the profile; this repo's
	# own agents (.claude/agents/) work on the kit itself.
	case "$agent" in plugins/*)
		grep -q 'project-profile' "$agent" || err "$agent: never mentions the project profile" ;;
	esac
done

# Description budgets. Every skill's and agent's description is in every session of
# every repo that enables its plugin, and Claude Code drops whole descriptions (the
# built-in skills' mostly last, the rest by use) once the listing passes its budget. So each plugin's descriptions
# have a total they may not pass, in scripts/description-budgets.tsv: growing one means
# raising the number in the same PR, where a reviewer sees it. The total is in bytes
# (`wc -c`: the same on macOS and Linux whatever the locale, and the same as characters
# unless a description holds a non-ASCII one), and includes a when_to_use line, which
# the listing appends to the description.
budgets=scripts/description-budgets.tsv
if [ ! -f "$budgets" ]; then
	err "no $budgets (one line per plugin: <plugin><TAB><its descriptions' total size>)"
else
	budget_line=""
	for plugin_dir in plugins/*/; do
		[ -d "$plugin_dir" ] || continue
		p=$(basename "$plugin_dir")
		total=0
		for f in "$plugin_dir"skills/*/SKILL.md "$plugin_dir"agents/*.md; do
			[ -f "$f" ] || continue
			d=$(awk 'NR == 1 { next } /^---$/ { exit } /^(description|when_to_use): / { sub(/^[a-z_]+: /, ""); printf "%s", $0 }' "$f")
			total=$((total + $(printf '%s' "$d" | wc -c)))
		done
		budget=$(awk -F '\t' -v p="$p" '$1 == p { print $2; exit }' "$budgets")
		lines_for_p=$(awk -F '\t' -v p="$p" '$1 == p { n++ } END { print n + 0 }' "$budgets")
		if [ "$lines_for_p" -gt 1 ]; then
			err "$budgets: $lines_for_p lines for $p (a merge of two changes?): keep one"
		elif [ -z "$budget" ]; then
			err "$p: no line in $budgets (its descriptions total $total; add \"$p<TAB>$total\")"
		elif ! [[ "$budget" =~ ^[0-9]+$ ]]; then
			err "$budgets: the budget for $p must be a whole number, not '$budget'"
		elif [ "$total" -gt "$budget" ]; then
			err "$p: its descriptions total $total bytes, over the budget of $budget in $budgets. Shorten one, or raise the budget in this PR and say why (the listing is shared by every enabled plugin)"
		else
			[ "$total" -eq "$budget" ] || echo "ℹ $p: its descriptions total $total, under the budget of $budget: lower the budget to $total to keep the gain"
			budget_line="$budget_line $p $total/$budget,"
		fi
	done
	while IFS=$'\t' read -r name _ || [ -n "$name" ]; do
		case "$name" in '' | '#'*) continue ;; esac
		[ -d "plugins/$name" ] || err "$budgets: '$name' isn't a plugin under plugins/"
	done <"$budgets"
	[ -z "$budget_line" ] || echo "✔ description budgets:${budget_line%,}"
fi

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

# Step citations. Skills cite each other's steps by number ("`kit-dev:work-step` step
# 7's rules"), across plugins too, and nothing else notices when a skill gains,
# loses, or renumbers a step. So every "`<skill>` step N" or "section N" (with or
# without the plugin, and "`<skill>` skill's step N") must name a "## N." heading that
# skill has. A bare name is looked up in the citing file's own plugin. This checks that
# the number exists, not that the step still says what the citation expects: after
# renumbering, read each citation. It reads the files git would publish under plugins/
# and .claude/, plus CLAUDE.md and the README: not docs/plans/ or a CHANGELOG.md (history
# cites old numbers) or the eval cases.
skill_steps=" "
for s in plugins/*/skills/*/SKILL.md; do
	[ -f "$s" ] || continue
	sp=${s#plugins/}; sp=${sp%%/*}; sk=$(basename "$(dirname "$s")")
	while IFS= read -r n; do
		[ -z "$n" ] || skill_steps="$skill_steps$sp:$sk#$n "
	done < <(sed -n 's/^## \([0-9][0-9]*\)\. .*/\1/p' "$s")
done
# Each file is read with its lines joined, so a citation that wraps onto the next line
# is seen; the price is that the message names the file, not the line.
# shellcheck disable=SC2016  # the backticks in the pattern below are literal
while IFS=$'\t' read -r file cite; do
	[ -n "$cite" ] || continue
	ref=${cite#\`}; ref=${ref%%\`*}
	n=${cite##* }
	case "$ref" in
		*:*) target=$ref ;;
		*) # A bare name: a skill of the plugin the citing file is in, or not a citation.
			case "$file" in plugins/*) own=${file#plugins/}; own=${own%%/*} ;; *) continue ;; esac
			target=$own:$ref ;;
	esac
	# An unknown skill isn't this check's business (the profile contract reports names).
	[ -f "plugins/${target%%:*}/skills/${target#*:}/SKILL.md" ] || continue
	case "$skill_steps" in
		*" $target#$n "*) ;;
		*) tail=${cite#\`}; tail=${tail#*\`}; tail=${tail#,}; tail=${tail# }
			err "$file: cites \`$ref\` $tail but plugins/${target%%:*}/skills/${target#*:}/SKILL.md has no \"## $n.\" heading" ;;
	esac
# (No apostrophe in a comment inside <( ): bash 3.2 reads it as an open quote.)
done < <(
	git ls-files -co --exclude-standard -- plugins .claude CLAUDE.md README.md 2>/dev/null | grep '\.md$' | grep -v '/CHANGELOG\.md$' | sort | while IFS= read -r f; do
		[ -f "$f" ] || continue
		tr '\n' ' ' <"$f" | tr -s ' ' | grep -oE '`[a-z0-9:-]+`( skill.s)?,? (step|section) [0-9]+' | sed "s|^|$f	|" || true
	done
)

# No machine paths or project names in anything git would publish (tracked files plus
# new files that aren't ignored). This script is skipped for the path check because the
# pattern itself matches.
publishable=()
# -z: NUL-separated, unquoted paths, so names with spaces or non-ASCII characters are
# still checked.
while IFS= read -r -d '' f; do
	if [ -f "$f" ]; then publishable+=("$f"); else err "can't read listed file: $f"; fi
done < <(git ls-files -z -co --exclude-standard)
# Windows: any drive letter, then one or more / or \ (one backslash as written, or two
# where a file escapes it), then Users in either case and another separator: without
# that last one, "https://users.example.com" reads as drive "s:" and a home directory.
# (The letter before the drive can't be ruled out: JSON-escaped text has "\nC:\\Users".)
if grep -nE '/Users/|/home/[a-z]|[A-Za-z]:[/\\]+[Uu]sers[/\\]' "${publishable[@]}" | grep -v '^scripts/check.sh:'; then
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

# External tools. Locally a missing tool is a warning; in CI ($CI is set) it's an
# error, so a broken install can't turn the required check green.
need_tool() {
	if [ -n "${CI:-}" ]; then err "$1 not found; CI must run this check"; else echo "⚠ $1 not found: skipping $2"; fi
}

# A plan's Progress log names the PR that completed each step: every dated row's PR
# column holds kit#<number>. The number isn't known until the PR is open, so a new row
# carries kit#? in the meantime. That placeholder is a warning locally (the branch has
# to be pushed before the PR can exist) and an error on GitHub Actions, so the PR can't
# merge until a follow-up commit fills the number in. Anything else in the column
# ("(this PR)", nothing) is an error everywhere.
plan_rows=$(awk -F '|' '
	/^\|[[:space:]]*[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][[:space:]]*\|/ {
		pr = $4; gsub(/^[[:space:]]+|[[:space:]]+$/, "", pr)
		if (pr == "kit#?") print "placeholder\t" FILENAME ":" FNR ": " $0
		else if (pr !~ /^kit#[0-9]+$/) print "bad\t" FILENAME ":" FNR ": " $0
	}' docs/plans/*.md 2>/dev/null || true)
bad_rows=$(printf '%s\n' "$plan_rows" | sed -n 's/^bad	//p')
placeholders=$(printf '%s\n' "$plan_rows" | sed -n 's/^placeholder	//p')
if [ -n "$bad_rows" ]; then
	echo "$bad_rows"
	err "a plan's Progress log row needs kit#<number> in its PR column (above), or kit#? until the PR is open"
fi
if [ -n "$placeholders" ]; then
	echo "$placeholders"
	if [ -n "${GITHUB_ACTIONS:-}" ]; then
		err "a plan's Progress log still has the placeholder kit#? (above): put the PR's number in"
	else
		echo "⚠ a plan's Progress log has the placeholder kit#? (above): put the PR's number in once the PR is open; CI fails until then"
	fi
fi

# Version bumps. A change under plugins/<p>/ reaches consuming repos only through a
# new version in its plugin.json, so a change without a bump is shipped to no one.
# Uncommitted and untracked files count, so the bump is caught before the commit.
# Every git call here is guarded: under set -e an unguarded failure would end
# check.sh with no message and skip the checks after it.
plugin_version() { # <plugin.json path or - for stdin>; empty if missing or unparseable
	jq -r '.version // empty' "$1" 2>/dev/null || true
}
semver_ok() { [[ "$1" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; }
semver_gt() { # <a> <b>: a > b, for plain MAJOR.MINOR.PATCH
	local a1 a2 a3 b1 b2 b3
	IFS=. read -r a1 a2 a3 <<<"$1"; IFS=. read -r b1 b2 b3 <<<"$2"
	[ "$a1" -ne "$b1" ] && { [ "$a1" -gt "$b1" ]; return; }
	[ "$a2" -ne "$b2" ] && { [ "$a2" -gt "$b2" ]; return; }
	[ "$a3" -gt "$b3" ]
}
# Base: KIT_BASE when CI passes one (the PR's base commit, or the commit before a
# push to main), so every commit a push or PR adds is checked. Otherwise the merge base
# with origin/main; on main itself that's HEAD, which still checks uncommitted edits.
# During a merge (MERGE_HEAD set: the pre-commit hook runs before the merge commit
# exists) it's the merge base of origin/main and the commit being made, HEAD merged with
# MERGE_HEAD: HEAD alone is the branch's old tip, whose base is from before what the
# merge brings in, so main's own changes would look like the branch's, needing a bump.
base="" base_note=""
if [ -n "${KIT_BASE:-}" ] && [ "${KIT_BASE}" != "0000000000000000000000000000000000000000" ]; then
	base=$(git rev-parse -q --verify "${KIT_BASE}^{commit}" 2>/dev/null || true)
	[ -n "$base" ] || base_note="KIT_BASE ${KIT_BASE} isn't a commit in this checkout"
elif git rev-parse -q --verify origin/main >/dev/null 2>&1; then
	if merging=$(git rev-parse -q --verify "MERGE_HEAD^{commit}" 2>/dev/null); then
		base=$(git merge-base origin/main HEAD "$merging" 2>/dev/null || true)
		[ -n "$base" ] || base_note="no merge base between origin/main and the merge in progress (HEAD and MERGE_HEAD)"
	else
		base=$(git merge-base HEAD origin/main 2>/dev/null || true)
		[ -n "$base" ] || base_note="no merge base between HEAD and origin/main"
	fi
else
	base_note="no origin/main"
fi
if ! command -v jq >/dev/null; then
	need_tool jq "the version-bump check"
elif [ -n "$base" ]; then
	for dir in plugins/*/; do
		p=$(basename "$dir")
		pj=plugins/$p/.claude-plugin/plugin.json
		if ! git cat-file -e "$base:$pj" 2>/dev/null; then
			continue   # new plugin: nothing to compare with (the marketplace check covers it)
		fi
		if git diff --quiet "$base" -- "plugins/$p" 2>/dev/null \
			&& [ -z "$(git ls-files -o --exclude-standard -- "plugins/$p" 2>/dev/null || true)" ]; then
			continue   # unchanged
		fi
		old=$( (git show "$base:$pj" 2>/dev/null || true) | plugin_version -)
		if [ ! -f "$pj" ]; then
			err "plugins/$p changed but $pj is missing"; continue
		fi
		new=$(plugin_version "$pj")
		if ! semver_ok "$new"; then
			err "$pj: version '$new' isn't plain MAJOR.MINOR.PATCH"
		elif ! semver_ok "$old"; then
			err "plugins/$p: can't read the version at the base ($old); fix it by hand"
		elif [ "$new" = "$old" ]; then
			err "plugins/$p changed since its base but its version is still $old: bump plugin.json"
		elif ! semver_gt "$new" "$old"; then
			err "plugins/$p: version went from $old down to $new"
		fi
	done
elif [ "$base_note" = "no origin/main" ] && [ -z "${GITHUB_ACTIONS:-}" ]; then
	echo "⚠ version-bump check skipped: no origin/main (git fetch origin main)"
else
	err "version-bump check can't run: $base_note"
fi

# Changelogs. A version is all a consuming repo sees of a change, so each plugin keeps a
# CHANGELOG.md, newest first, and its newest entry is for the version in plugin.json:
# a bump without an entry, or an entry without the bump, fails here. An entry is a
# "## <version>" heading (a date may follow) with at least one line under it.
if command -v jq >/dev/null; then
	for pj in plugins/*/.claude-plugin/plugin.json; do
		[ -f "$pj" ] || continue
		p=${pj#plugins/}; p=${p%%/*}
		v=$(plugin_version "$pj")
		semver_ok "$v" || continue   # the version check above reports a bad one
		log=plugins/$p/CHANGELOG.md
		if [ ! -f "$log" ]; then
			err "plugins/$p has no CHANGELOG.md: add one, with a \"## $v\" entry saying what changed for a repo that uses the plugin"
			continue
		fi
		top=$(sed -n 's/^## \([^ ]*\).*/\1/p' "$log" | head -1)
		if [ "$top" != "$v" ]; then
			err "$log: its newest entry is \"## ${top:-(none)}\" but plugin.json says $v: add a \"## $v\" entry at the top (what changed for a repo that uses the plugin, and what it has to do)"
		elif ! awk -v v="$v" '
			$1 == "##" && $2 == v { on = 1; next }
			on && /^## / { exit }
			on && NF { body = 1 }
			END { exit !body }' "$log"; then
			err "$log: the \"## $v\" entry is empty"
		fi
	done
fi

# Eval fixtures write a small profile for the case to run against. Each is a hand-made
# copy, so every heading and "- **Label:**" one uses must exist in the template: a
# fixture with a line the template dropped or renamed would test skills against a
# profile no repo has. (Headings and labels are read as skill-contract.awk reads the
# template; a fixture needn't have every line.)
fixture_problems=$(
	for fx in plugins/*/evals/*/fixture.sh evals/*/fixture.sh; do
		[ -f "$fx" ] || continue
		awk -v fx="$fx" -v tpl=plugins/kit-dev/skills/project-profile/template.md '
			BEGIN {   # the template, read here: FNR == NR misreads an empty first file
				while ((getline line < tpl) > 0) {
					if (line ~ /^## /) { h = substr(line, 4); sub(/[ \t]+$/, "", h); heads[h] = 1 }
					else if (h != "" && line ~ /^- \*\*[^*]+:\*\*/) { l = line; sub(/^- \*\*/, "", l); sub(/:\*\*.*/, "", l); labels[h " → " l] = 1 }
				}
				close(tpl)
			}
			# Only the here-document written to the profile: a fixture also writes roadmaps
			# and workflow files, whose headings are their own.
			!inp && /project-profile\.md[ \t]*<</ {
				end = $0; sub(/.*<<-?[ \t]*/, "", end); gsub(/[\047"\\]/, "", end); sub(/[ \t].*/, "", end)
				inp = 1; fh = ""; next
			}
			!inp { next }
			$0 == end { inp = 0; next }
			/^## / { fh = substr($0, 4); sub(/[ \t]+$/, "", fh); if (!(fh in heads)) print fx ": profile heading \"## " fh "\" isn\047t in template.md"; next }
			fh != "" && /^- \*\*[^*]+:\*\*/ {
				l = $0; sub(/^- \*\*/, "", l); sub(/:\*\*.*/, "", l)
				if ((fh in heads) && !((fh " → " l) in labels)) print fx ": profile line \"" fh " → " l "\" isn\047t in template.md"
			}
		' "$fx"
	done
)
if [ -n "$fixture_problems" ]; then
	printf '%s\n' "$fixture_problems" | sed 's/^/✘ /'
	fail=1
fi

# Plugin manifests must agree with the marketplace, both ways: every plugin here is
# listed once, under its own name and path, and every local entry in the list is a
# plugin here. Parsed with jq, so reformatting a manifest can't hide a mismatch.
# (`claude plugin validate`, below, checks the rest of both schemas.)
if command -v jq >/dev/null; then
	market=.claude-plugin/marketplace.json
	if ! jq -e '(.plugins | type == "array") and all(.plugins[]; (.name | type) == "string")' "$market" >/dev/null 2>&1; then
		err "$market: needs a plugins list in which every entry has a name"
	else
		for manifest in plugins/*/.claude-plugin/plugin.json; do
			[ -f "$manifest" ] || continue
			p=$(basename "$(dirname "$(dirname "$manifest")")")
			name=$(jq -r '.name // empty' "$manifest" 2>/dev/null || true)
			[ "$name" = "$p" ] || err "$manifest: name must be '$p' (found '${name:-none or unreadable}')"
			listed=$(jq -r --arg p "$p" '[.plugins[] | select(.name == $p) | .source | tostring] | join(" ")' "$market" 2>/dev/null || true)
			[ "$listed" = "./plugins/$p" ] \
				|| err "$market must list $p exactly once, with source ./plugins/$p (found: ${listed:-no entry})"
		done
		# Entries whose source is a local path; one that points elsewhere (an object
		# source) is validated by the CLI, not here.
		while IFS=$'\t' read -r listed src; do
			[ -n "$listed" ] || continue
			[ -f "${src#./}/.claude-plugin/plugin.json" ] || err "$market lists '$listed' at $src, which isn't a plugin"
		done < <(jq -r '.plugins[] | select(.source | type == "string") | [.name, .source] | @tsv' "$market" 2>/dev/null || true)
	fi
elif [ -z "${CI:-}" ]; then
	need_tool jq "the manifest and marketplace check"   # in CI the version-bump check already reported it
fi

# ShellCheck every shell script: repo scripts, git hooks (no extension), any script
# shipped with a skill, and the eval fixtures (a plugin's, and the cross-plugin suite's).
shell_scripts=()
while IFS= read -r -d '' f; do shell_scripts+=("$f"); done \
	< <(find scripts plugins evals .claude -type f \( -name '*.sh' -o -path 'scripts/hooks/*' \) -print0 2>/dev/null)
if [ ${#shell_scripts[@]} -gt 0 ]; then
	if command -v shellcheck >/dev/null; then
		shellcheck "${shell_scripts[@]}" || err "shellcheck found problems (above)"
	else
		need_tool shellcheck "ShellCheck on ${#shell_scripts[@]} scripts"
	fi
fi

# actionlint on this repo's own workflows. A workflow GitHub can't parse fails as
# "invalid workflow" with no run to read, and one of the jobs here has write access.
workflows=()
while IFS= read -r -d '' f; do workflows+=("$f"); done \
	< <(find .github/workflows -type f \( -name '*.yml' -o -name '*.yaml' \) -print0 2>/dev/null)
if [ ${#workflows[@]} -gt 0 ]; then
	if command -v actionlint >/dev/null; then
		if actionlint "${workflows[@]}"; then
			echo "✔ actionlint: ${#workflows[@]} workflow(s)"
		else
			err "actionlint found problems (above)"
		fi
	else
		need_tool actionlint "actionlint on ${#workflows[@]} workflow(s)"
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

# The scripts' own tests (scripts/tests/): every case a script claims to handle, run
# against throwaway repos. A test that runs check.sh itself sets KIT_SKIP_SCRIPT_TESTS,
# so the suite doesn't start itself again; KIT_TESTS_ONLY narrows it to one file. Both
# say so in the output, so a stray export can't quietly thin the check. KIT_ROOT (which
# points the suite at another checkout) is dropped: check.sh tests THIS checkout.
unset KIT_ROOT
if [ "$fast" -eq 1 ] && [ -n "${CI:-}" ]; then
	err "--fast leaves out the script tests, and CI must run them: run scripts/check.sh with no flag"
elif [ "$fast" -eq 1 ]; then
	echo "ℹ script tests skipped (--fast): the full check runs them, at the push at the latest"
elif [ -n "${KIT_SKIP_SCRIPT_TESTS:-}" ]; then
	echo "ℹ script tests skipped (KIT_SKIP_SCRIPT_TESTS is set)"
elif ! command -v jq >/dev/null; then
	[ -n "${CI:-}" ] || need_tool jq "the script tests"   # in CI the version-bump check already reported it
elif out=$(scripts/tests/run.sh ${KIT_TESTS_ONLY:+"$KIT_TESTS_ONLY"} 2>&1); then
	echo "✔ script tests: $(grep -Eo '✔ [0-9]+ cases' <<<"$out" | awk '{n += $2} END {print n + 0}') cases${KIT_TESTS_ONLY:+ (only: $KIT_TESTS_ONLY)}"
else
	echo "$out"
	err "script tests failed (above)"
fi

if [ $fail -eq 0 ]; then
	if [ "$fast" -eq 1 ]; then echo "✔ kit checks passed (--fast: without the script tests)"; else echo "✔ kit checks passed"; fi
fi
exit $fail
