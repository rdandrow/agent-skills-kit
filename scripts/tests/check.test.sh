#!/usr/bin/env bash
# shellcheck disable=SC2016  # patterns and commands here hold literal $ and backticks
# Cases for scripts/check.sh: each one plants a single problem in a throwaway copy of
# this repo and requires check.sh to fail with that problem's own message.
#
# The copy is every file git would publish from $KIT, committed fresh, with a remote
# whose main is that commit (the version-bump check compares against origin/main). The
# nested check.sh runs with KIT_SKIP_SCRIPT_TESTS, so it doesn't start this suite again,
# and on a PATH without shellcheck and claude, so a case takes a fraction of a second:
# those two tools' own findings aren't what these cases are about.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"

command -v jq >/dev/null || { echo "  ✘ these cases need jq"; exit 2; }
copy=$T/kit
mkdir -p "$copy"
# List the files with the user's own git config (lib.sh hides it for everything else):
# the real check.sh honors their global excludes file, so the copy must too.
(cd "$KIT" && env -u GIT_CONFIG_GLOBAL -u GIT_CONFIG_NOSYSTEM git ls-files -co --exclude-standard -z | tar --null -T - -cf -) \
	| (tar -xf - -C "$copy"; rc=$?; cat >/dev/null; exit $rc) || exit 2   # cat: see prove.sh
git init -q -b main "$copy" && cd "$copy" || exit 2
# A real plan row may be waiting for its PR number (kit#? in the PR column), which
# check.sh fails on GitHub Actions. The copy starts without any, so the cases don't
# change with the state of the branch they run on.
for f in docs/plans/*.md; do
	sed 's/| *kit#? *|/| kit#0 |/' "$f" >"$T/plan.tmp" && cat "$T/plan.tmp" >"$f" || exit 2
done
git add -A && git commit -qm "the kit" || exit 2
git init -q --bare "$T/remote.git" && git remote add origin "$T/remote.git" && git push -q origin main 2>/dev/null || exit 2
# A made-up term, written in two pieces so that this file doesn't contain it: the copy
# includes this file, and the scan would find it there.
term="zeta""quux"
printf '%s  # a made-up consuming repo\n' "$term" >"$T/terms"

# The tools check.sh needs, and nothing else (no shellcheck, no claude).
mkdir -p "$T/bin" "$T/bin-nojq"
# (`type -P`: the file on disk, even for names that are also shell builtins. GNU xargs
# runs `echo` from PATH, so it's on the list.)
for tool in bash sh git awk grep sed head tail basename dirname wc find xargs cat tr sort mktemp rm env printf echo cut jq; do
	path=$(type -P "$tool") || { echo "  ✘ these cases need $tool"; exit 2; }
	ln -s "$path" "$T/bin/$tool"
	[ "$tool" = jq ] || ln -s "$path" "$T/bin-nojq/$tool"
done

check() { # [VAR=value...]: run the copy's check.sh in a clean environment
	env -i HOME="$T" PATH="$T/bin" FORBIDDEN_TERMS_FILE="$T/terms" KIT_SKIP_SCRIPT_TESTS=1 \
		GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
		GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid \
		"$@" scripts/check.sh
}
# restore: put the copy back to its committed state before the next case.
restore() { git reset -q --hard HEAD; git clean -fdq; }
# planted <name> <want rc> <pattern> [VAR=value...]: run check, then restore.
planted() { local name=$1 rc=$2 pattern=$3; shift 3; t "$name" "$rc" "$pattern" check "$@"; restore; }
edit() { # <file> <sed expression>. A case built on an edit that changed nothing proves nothing.
	sed "$2" "$1" >"$T/edit.tmp" || return
	if cmp -s "$T/edit.tmp" "$1"; then _report FAIL "fixture: sed '$2' changed nothing in $1" "the file these cases edit has changed; update the case"; fi
	cat "$T/edit.tmp" >"$1"
}
set_version() { # <plugin> <new version>: plugin.json only
	jq --arg v "$2" '.version = $v' "plugins/$1/.claude-plugin/plugin.json" >"$T/pj.tmp" && cat "$T/pj.tmp" >"plugins/$1/.claude-plugin/plugin.json"
}
bump() { # <plugin> <new version>: the version, and its changelog entry at the top
	set_version "$1" "$2"
	awk -v v="$2" '!done && /^## / { print "## " v " (2026-01-01)"; print ""; print "- A change made by a test."; print ""; done = 1 } { print }' \
		"plugins/$1/CHANGELOG.md" >"$T/cl.tmp" && cat "$T/cl.tmp" >"plugins/$1/CHANGELOG.md"
}
version() { jq -r .version "plugins/$1/.claude-plugin/plugin.json"; }
skill=plugins/kit-ci/skills/lighthouse-ci/SKILL.md
agent=plugins/kit-agents/agents/docs-researcher.md
market=.claude-plugin/marketplace.json

t "the untouched copy passes" 0 'kit checks passed' check

# --- skills and agents -------------------------------------------------------------------
edit "$skill" '1d';                                planted "a skill without frontmatter"        1 "lighthouse-ci/SKILL.md: missing frontmatter"
edit "$skill" 's/^name: lighthouse-ci$/name: lighthouse/'; planted "a skill named differently from its directory" 1 "frontmatter name must be 'lighthouse-ci'"
edit "$skill" '/^description: /d';                 planted "a skill without a description"      1 "lighthouse-ci/SKILL.md: missing description"
long=$(printf 'word %.0s' $(seq 260))
edit "$skill" "s/^description: .*/description: $long/"; planted "a description over 1024 characters" 1 "description is [0-9]+ chars \(max 1024\)"
# Changelogs: a plugin's newest entry is for the version in its plugin.json.
log=plugins/kit-ci/CHANGELOG.md
echo "a new sentence" >>"$skill"; set_version kit-ci 9.9.9
planted "a version bump with no changelog entry"   1 "plugins/kit-ci/CHANGELOG.md: its newest entry is \"## [0-9.]+\" but plugin.json says 9\.9\.9: add a \"## 9\.9\.9\" entry at the top"
edit "$log" '1,/^## /s/^## .*/## 9.9.9\
\
- Written before the version was bumped.\
\
&/'
planted "a changelog entry with no version bump"   1 "plugins/kit-ci/CHANGELOG.md: its newest entry is \"## 9\.9\.9\" but plugin.json says [0-9.]+:"
echo "a new sentence" >>"$skill"; set_version kit-ci 9.9.9
edit "$log" '1,/^## /s/^## .*/## 9.9.9\
\
&/'
planted "an entry with nothing under it"           1 "plugins/kit-ci/CHANGELOG.md: the \"## 9\.9\.9\" entry is empty"
echo "a new sentence" >>"$skill"; bump kit-ci 9.9.9
planted "a bump with its entry, date and all, passes" 0 'kit checks passed'
echo "a new sentence" >>"$skill"; bump kit-ci 9.9.9
edit "$log" 's/^## 9\.9\.9 (2026-01-01)$/## 9.9.90 (2026-01-01)/'
planted "a version that only begins with the right digits isn't the entry" 1 "its newest entry is \"## 9\.9\.90\" but plugin.json says 9\.9\.9:"
git rm -q "$log"; set_version kit-ci 9.9.9
planted "a plugin with no changelog"               1 "plugins/kit-ci has no CHANGELOG.md: add one, with a \"## 9\.9\.9\" entry"

# Eval fixtures: a fixture profile's headings and labels must be the template's.
fixture=$(find evals -name fixture.sh | sort | head -1)
[ -n "$fixture" ] || _report FAIL "fixture: no evals/*/fixture.sh in the copy" "the cross-plugin suite has moved; update the cases"
edit "$fixture" 's/^- \*\*Baseline (all gates):\*\*/- **Baseline command:**/'
planted "a fixture profile line the template doesn't have" 1 "$fixture: profile line \"Test → Baseline command\" isn.t in template\.md"
edit "$fixture" 's/^## Branching$/## Branches/'
planted "a fixture profile heading the template doesn't have" 1 "$fixture: profile heading \"## Branches\" isn.t in template\.md"
edit plugins/kit-dev/skills/project-profile/template.md 's/^- \*\*Merge method:\*\*/- **Merge style:**/'
bump kit-dev 9.9.9
planted "a template line renamed under the fixtures that use it" 1 "fixture\.sh: profile line \"Branching → Merge method\" isn.t in template\.md"

# Step citations: "`<skill>` step N" must name a "## N." heading that skill has.
ws=plugins/kit-dev/skills/work-step/SKILL.md
edit "$ws" 's/^## 7\. Commit and PR$/## 8. Commit and PR/'
bump kit-dev 9.9.9;                                planted "a renumbered step breaks another plugin's citation of it" 1 "plugins/kit-ci/skills/watch-pr-ci/SKILL.md: cites \`kit-dev:work-step\` step 7 but plugins/kit-dev/skills/work-step/SKILL.md has no \"## 7\.\" heading"
edit "$ws" 's/^## 7\. Commit and PR$/## 8. Commit and PR/'
bump kit-dev 9.9.9;                                planted "…and this repo's own skills that cite it" 1 "\.claude/skills/kit-skill-review/SKILL.md: cites \`kit-dev:work-step\` step 7 but"
edit "$ws" 's/^## 6\. Review before pushing$/## 9. Review before pushing/'
bump kit-dev 9.9.9;                                planted "…and CLAUDE.md" 1 "^✘ CLAUDE.md: cites \`kit-dev:work-step\` step 6 but"
printf '\nFor formatting, see `kit-dev:work-step`, step 9.\n' >>plugins/kit-ci/skills/lighthouse-ci/SKILL.md
bump kit-ci 9.9.9;                                 planted "a citation with a comma before \"step\" is read, and quoted cleanly" 1 "lighthouse-ci/SKILL.md: cites \`kit-dev:work-step\` step 9 but"
mkdir -p plugins/kit-ci/evals/results/old-run
printf 'An old report: `kit-dev:work-step` step 9.\n' >plugins/kit-ci/evals/results/old-run/report.md
planted "a gitignored file isn't read: only what git would publish" 0 'kit checks passed'
edit plugins/kit-dev/skills/run-locally/SKILL.md 's/^## 5\. /## 6. /'
bump kit-dev 9.9.9;                                planted "a bare name is looked up in the citing skill's own plugin" 1 "plugins/kit-dev/skills/wrap-up/SKILL.md: cites \`run-locally\` step 5 but plugins/kit-dev/skills/run-locally/SKILL.md has no"
edit plugins/kit-dev/skills/wrap-up/SKILL.md 's/^## 3\. /## 9. /'
bump kit-dev 9.9.9;                                planted "\"the \`x\` skill's step N\" is a citation too" 1 "project-profile/SKILL.md: cites \`wrap-up\` skill.s step 3 but"
edit plugins/kit-ci/skills/dependency-upgrades/SKILL.md 's/^## 3\. /## 9. /'
bump kit-ci 9.9.9;                                 planted "…and so is \"section N\"" 1 "add-package/SKILL.md: cites \`kit-ci:dependency-upgrades\` section 3 but"
printf '\nWhen done, stop it (`kit-dev:run-locally`\n  step 9, if it is enabled).\n' >>plugins/kit-ci/skills/lighthouse-ci/SKILL.md
bump kit-ci 9.9.9;                                 planted "a citation that wraps onto the next line is still read" 1 "lighthouse-ci/SKILL.md: cites \`kit-dev:run-locally\` step 9 but"
printf '\nSee `some-tool` step 3, and run `npm test` section 2 of the docs.\n' >>plugins/kit-ci/skills/lighthouse-ci/SKILL.md
bump kit-ci 9.9.9;                                 planted "a backticked word that isn't a skill is no citation" 0 'kit checks passed'
# Description budgets: each plugin's descriptions (skills and agents) have a total they
# may not pass without the number being raised in the same change. The cases set each
# budget to that plugin's total in the copy first (exact fits it): they'd otherwise
# depend on how much slack the real file happens to have.
budgets=scripts/description-budgets.tsv
totals=$(check KIT_SKIP_SCRIPT_TESTS=1 | grep 'description budgets:')
exact() { # <plugin>: set its budget line to its current total
	local n; n=$(sed -E "s/.* $1 ([0-9]+)\/[0-9]+.*/\1/" <<<"$totals")
	case "$n" in '' | *[!0-9]*) _report FAIL "fixture: no total for $1 in: $totals" "the budgets line has changed; update the case" ;; esac
	sed "s/^$1	.*/$1	$n/" "$budgets" >"$T/b.tmp" && cat "$T/b.tmp" >"$budgets"
}
grow='s/^description: \(.*\)$/description: \1 And one more sentence nobody budgeted for./'
t "the budgets as they are: every plugin at or under its own" 0 '✔ description budgets: kit-agents [0-9]+/[0-9]+, kit-browser ' check
exact kit-ci; edit "$skill" "$grow"
bump kit-ci 9.9.9;                                 planted "a longer skill description goes over its plugin's budget" 1 "kit-ci: its descriptions total [0-9]+ bytes, over the budget of [0-9]+ in scripts/description-budgets\.tsv"
exact kit-agents; edit "$agent" "$grow"
bump kit-agents 9.9.9;                             planted "an agent's description counts toward its plugin's" 1 "kit-agents: its descriptions total [0-9]+ bytes, over the budget"
exact kit-ci; edit "$skill" 's/^description: \(.*\)$/description: \1\
when_to_use: And a second field the listing appends to the first./'
bump kit-ci 9.9.9;                                 planted "a when_to_use line counts too" 1 "kit-ci: its descriptions total [0-9]+ bytes, over the budget"
edit "$skill" "$grow"
edit "$budgets" 's/^kit-ci	.*/kit-ci	99999/'
bump kit-ci 9.9.9;                                 planted "raising the budget in the same change lets it through" 0 "kit-ci: its descriptions total [0-9]+, under the budget of 99999: lower the budget to [0-9]+"
edit "$skill" 's/^description: \(.*\)$/description: >-\
  \1/'
bump kit-ci 9.9.9;                                 planted "a description written as a block scalar is refused, not counted as two bytes" 1 "lighthouse-ci/SKILL.md: description \(and when_to_use\) must each be on one line"
edit "$skill" 's/^description: \(.*\) Use when \(.*\)$/description: \1\
  Use when \2/'
bump kit-ci 9.9.9;                                 planted "…and so is one continued on the next line" 1 "lighthouse-ci/SKILL.md: description \(and when_to_use\) must each be on one line"
edit "$skill" 's/^description: \(.*\)$/description: Run the gate: \1/'
bump kit-ci 9.9.9;                                 planted "a description with \": \" in it isn't strict YAML" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: it holds a colon followed by a space or tab, which makes a strict YAML parser refuse the whole frontmatter"
edit "$skill" 's/^description: \(.*\)$/description: \1 #1 choice/'
bump kit-ci 9.9.9;                                 planted "…nor one with \" #\", which starts a comment" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: it holds a # after a space or tab, which starts a comment and cuts the value short"
edit "$skill" 's/^description: \(.*\)$/description: "\1"/'
bump kit-ci 9.9.9;                                 planted "a quoted description is refused: reword, don't quote" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, \", is YAML syntax"
edit "$skill" 's/^description: \(.*\)$/description: \1 Mind the gaps:/'
bump kit-ci 9.9.9;                                 planted "…and so is one ending with a colon" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: it ends with a colon, which makes a strict YAML parser refuse"
edit "$skill" 's/^description: \(.*\)$/description: \1\
when_to_use: Also when: the budget moves./'
bump kit-ci 9.9.9;                                 planted "a when_to_use line is held to the same rule" 1 "lighthouse-ci/SKILL.md: when_to_use isn't plain YAML: it holds a colon followed by a space or tab"
edit "$skill" 's/^description: \(.*\)$/description: \1 See kit-ci:watch-pr-ci, at 10:30 or so./'
edit "$budgets" 's/^kit-ci	.*/kit-ci	99999/'
bump kit-ci 9.9.9;                                 planted "a colon with no space after it is plain YAML" 0 "kit checks passed"
edit "$skill" 's/^description: \(.*\)$/description: \1	#1 choice/'
bump kit-ci 9.9.9;                                 planted "a tab before # starts a comment too" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: it holds a # after a space or tab"
edit "$skill" 's/^description: \(.*\)$/description: Run it:	\1/'
bump kit-ci 9.9.9;                                 planted "…and a tab after a colon is a mapping too" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: it holds a colon followed by a space or tab"
edit "$skill" "s/^description: \\(.*\\)\$/description: 'Run' \\1/"
bump kit-ci 9.9.9;                                 planted "a description starting with a single quote" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, ', is YAML syntax"
edit "$skill" 's/^description: \(.*\)$/description: [lhci] \1/'
bump kit-ci 9.9.9;                                 planted "…or a bracket" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, \[, is YAML syntax"
edit "$skill" 's/^description: \(.*\)$/description: , \1/'
bump kit-ci 9.9.9;                                 planted "…or a comma" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, ,, is YAML syntax"
edit "$skill" 's/^description: \(.*\)$/description: - \1/'
bump kit-ci 9.9.9;                                 planted "…or a dash and a space, a list item" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, -, is YAML syntax"
edit "$skill" 's/^description: \(.*\)$/description: -lhci \1/'
edit "$budgets" 's/^kit-ci	.*/kit-ci	99999/'
bump kit-ci 9.9.9;                                 planted "a dash with no space after it is plain text" 0 "kit checks passed"
edit "$skill" 's/^description: \(.*\)$/description: :lhci \1/'
bump kit-ci 9.9.9;                                 planted "…but a leading colon is refused even with none (Ruby refuses it)" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, :, is YAML syntax"
edit "$skill" 's/^description: .*$/description: /'
bump kit-ci 9.9.9;                                 planted "an empty description is refused as missing" 1 "lighthouse-ci/SKILL.md: missing description"
edit "$skill" 's/^description: .*$/description: /'
bump kit-ci 9.9.9;                                 tn "…and not also as YAML (BSD awk finds an empty string at index 1)" 1 "isn't plain YAML" check; restore
edit "$skill" 's/^description: .*$/description:    /'
bump kit-ci 9.9.9;                                 planted "…and so is one of spaces alone" 1 "lighthouse-ci/SKILL.md: missing description"
edit "$skill" 's/^description: \(.*\)$/description:   [lhci] \1/'
bump kit-ci 9.9.9;                                 planted "extra spaces before the value don't hide its first character" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, \[, is YAML syntax"
edit "$skill" 's/^description: \(.*\)$/description: -	\1/'
bump kit-ci 9.9.9;                                 planted "a dash and a tab is a list item too" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, -, is YAML syntax"
edit "$agent" 's/^description: \(.*\)$/description: Note: \1/'
bump kit-agents 9.9.9;                             planted "an agent's description is held to it too" 1 "\.md: description isn't plain YAML: it holds a colon followed by a space or tab"
edit "$skill" 's/^description: .*$/description: true/'
bump kit-ci 9.9.9;                                 planted "a one-word description is refused: YAML reads true, ~, or 123 as something other than text" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: it is one word, which YAML can read as a number, a boolean, a date, or null"
edit "$skill" 's/^description: .*$/description: 2026-12-13   /'
bump kit-ci 9.9.9;                                 planted "…and blanks after the word don't hide that it's one" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: it is one word"
edit "$skill" 's/^description: \(.*\)$/description: \1\
when_to_use:Also when the budget moves./'
bump kit-ci 9.9.9;                                 planted "a key with no space after its colon (a strict parser refuses the frontmatter)" 1 "lighthouse-ci/SKILL.md: when_to_use isn't plain YAML: its key is not followed by a space"
edit "$skill" 's/^description: \(.*\)$/description: \1\
when_to_use:	Also when the budget moves./'
bump kit-ci 9.9.9;                                 planted "…or with a tab there, which the budget would count as nothing" 1 "lighthouse-ci/SKILL.md: when_to_use isn't plain YAML: its key is not followed by a space"
edit "$skill" 's/^description: \(.*\)$/description: \1\
when_to_use: /'
bump kit-ci 9.9.9;                                 planted "an empty when_to_use is null, not text" 1 "lighthouse-ci/SKILL.md: when_to_use isn't plain YAML: it is empty, which YAML reads as null: remove the line$"
edit "$skill" 's/^description: \(.*\)$/description: ? \1/'
bump kit-ci 9.9.9;                                 planted "a question mark and a space is a mapping key" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, \?, is YAML syntax"
edit "$skill" 's/^description: \(.*\)$/description: \&lhci \1/'
bump kit-ci 9.9.9;                                 planted "an ampersand first is an anchor" 1 "lighthouse-ci/SKILL.md: description isn't plain YAML: its first character, &, is YAML syntax"
# An awk that fails only for the plain-YAML program (the one given q), so the rest of
# check.sh runs as usual: the check must say it couldn't run, not pass.
mkdir -p "$T/bin-awk"
for tool in "$T"/bin/*; do [ "$(basename "$tool")" = awk ] || ln -s "$(readlink "$tool")" "$T/bin-awk/$(basename "$tool")"; done
printf '#!/bin/sh\ncase "$*" in *"q="*) exit 3 ;; esac\nexec "%s" "$@"\n' "$(readlink "$T/bin/awk")" >"$T/bin-awk/awk" && chmod +x "$T/bin-awk/awk"
t "an awk that fails doesn't pass the plain-YAML check" 1 "SKILL.md: the plain-YAML check couldn't run \(awk failed\)" check PATH="$T/bin-awk"
edit "$budgets" '/^kit-ci	/d';                        planted "a plugin with no budget line"       1 "kit-ci: no line in scripts/description-budgets\.tsv \(its descriptions total [0-9]+"
edit "$budgets" 's/^kit-ci	.*/kit-ci	lots/';         planted "a budget that isn't a number"       1 "the budget for kit-ci must be a whole number, not 'lots'"
edit "$budgets" 's/^kit-ci	\(.*\)$/kit-ci	99999\
kit-ci	\1/';                                       planted "two lines for one plugin"           1 "scripts/description-budgets\.tsv: 2 lines for kit-ci"
printf 'kit-nope\t500\n' >>"$budgets";             planted "a budget for a plugin that doesn't exist" 1 "'kit-nope' isn't a plugin under plugins/"
git rm -q "$budgets";                              planted "no budgets file"                    1 "no scripts/description-budgets\.tsv"
for i in $(seq 260); do echo "filler line $i" >>"$skill"; done
bump kit-ci 9.9.9;                                 planted "a skill over 250 lines only warns"  0 "lighthouse-ci/SKILL.md is [0-9]+ lines"
edit "$agent" 's/^tools: .*/tools: Read, Bash/';   planted "an agent with a tool that can change things" 1 "tool 'Bash' isn't on the read-only allow-list"
edit "$agent" '/^tools: /d';                       planted "an agent with no tools list"        1 "needs an explicit tools list"
edit "$agent" 's/^tools: \(.*\)/tools: \1\
permissionMode: plan/';                            planted "an agent with a field plugins ignore" 1 "'permissionMode' is ignored for plugin agents"
local_agent=.claude/agents/kit-consistency-checker.md
edit "$local_agent" 's/^tools: .*/tools: Read, Grep, Edit/'; planted "this repo's own agent is held to read-only too" 1 "kit-consistency-checker.md: tool 'Edit' isn't on the read-only allow-list"
edit "$local_agent" 's/^name: .*/name: other-name/';        planted "…and its name must match its file"   1 "kit-consistency-checker.md: frontmatter name must be 'kit-consistency-checker'"

# --- the profile contract (skill-contract.awk) ---------------------------------------------
echo 'See the profile'"'"'s **No Such Line** for details.' >>"$skill"
planted "a profile reference the template doesn't have" 1 "\*\*No Such Line\*\* isn't a heading or line in template.md"
edit "$skill" 's/`kit-dev:project-profile`/the profile skill/'
planted "an opening with no missing-profile fallback"   1 "opening doesn't say what to do when the profile is missing"
echo 'Then run `run-locally`.' >>"$skill"
planted "a bare skill name from another plugin"         1 '`run-locally` is in another plugin; write `kit-dev:run-locally`'
echo 'Then run `kit-dev:no-such-skill`.' >>"$skill"
planted "a namespaced name that doesn't exist"          1 "\`kit-dev:no-such-skill\` isn't a kit skill or agent"

# --- nothing machine- or project-specific is published --------------------------------------
home_dir="/Us""ers/someone/code"   # split, so this file doesn't trip the check itself
echo "see $home_dir" >>README.md;                  planted "an absolute machine path"           1 "absolute machine paths found"
# Windows paths, with one backslash each (as written, not JSON-escaped), and with a
# forward slash and another drive. Built from pieces, as above.
bs="\\"   # one backslash
echo "see C:${bs}Us""ers${bs}bob${bs}AppData" >>README.md; planted "a Windows machine path"    1 "absolute machine paths found"
echo "see D:/Us""ers/bob" >>README.md;             planted "…with a forward slash and another drive" 1 "absolute machine paths found"
echo "see c:${bs}us""ers${bs}bob" >>README.md;      planted "…in lower case"                    1 "absolute machine paths found"
echo "a log: x${bs}nC:${bs}${bs}Us""ers${bs}${bs}bob" >>README.md; planted "…after an escaped newline, backslashes doubled" 1 "absolute machine paths found"
# A URL whose host starts with "users." isn't a drive and a home directory.
echo "see https://us""ers.example.com/docs and D:/Us""ersGuide.pdf" >>README.md
tn "a URL whose host starts with users. isn't a machine path" 0 "absolute machine paths found" check; restore
echo "as used by $term" >>README.md;           planted "a forbidden term in a file"         1 "project-specific terms found"
echo "x" >"docs/$term.md";                         planted "a forbidden term in a file name"    1 "file name:.*$term"
planted "no terms file, locally: an error"              1 "the project-name scan couldn't run" FORBIDDEN_TERMS_FILE="$T/nope"
planted "no terms file, on GitHub Actions: skipped"     0 "GitHub Actions has no .forbidden-terms" FORBIDDEN_TERMS_FILE="$T/nope" GITHUB_ACTIONS=true
# A plan's Progress log: kit#<number> in every dated row's PR column. The placeholder
# kit#? is a warning locally and an error on GitHub Actions; anything else is an error
# everywhere. The cases use a plan file of their own.
row="| 2026-12-05 | 9.9 | kit#""? | a step whose PR isn't open yet |"
plan=docs/plans/zz-cases.md
echo "$row" >"$plan"; planted "a plan row with the PR placeholder only warns locally" 0 "⚠ a plan's Progress log has the placeholder kit#\\? \\(above\\): put the PR's number in once the PR is open"
echo "$row" >"$plan"; planted "…and names the file and line"              0 "$plan:1:.*9\\.9"
echo "$row" >"$plan"; planted "…and is an error on GitHub Actions"        1 "✘ a plan's Progress log still has the placeholder kit#\\?" GITHUB_ACTIONS=true
echo "$row" >"$plan"; planted "…but CI=1 set locally still only warns about it, so the first push can pass" 1 "⚠ a plan's Progress log has the placeholder" CI=1
echo "| 2026-12-05 | 9.9 | (this PR) | a habit |" >"$plan"; planted "any other text in the PR column is an error, locally too" 1 "$plan:1:.*this PR"
echo "| 2026-12-05 | 9.9 | (this PR) | a habit |" >"$plan"; planted "…with what the column takes" 1 "needs kit#<number> in its PR column \\(above\\), or kit#\\? until the PR is open"
echo "| 2026-12-05 | 9.9 |  | nothing |" >"$plan"; planted "an empty PR column is an error" 1 "needs kit#<number> in its PR column"
echo "| 2026-12-05 | 9.9 | kit#12 | done |" >"$plan"
tn "a row with its PR number is fine"                  0 "$plan" check; restore
echo "write kit#""? in the PR column until the PR is open" >"$plan"
tn "prose that mentions the placeholder isn't a row"   0 "$plan" check; restore

# --- version bumps ------------------------------------------------------------------------------
echo "a new sentence" >>"$skill";                  planted "a plugin changed without a bump"    1 "plugins/kit-ci changed since its base but its version is still $(version kit-ci)"
echo "a new sentence" >>"$skill"; bump kit-ci 9.9.9; planted "…with a bump it passes"           0 'kit checks passed'
echo "x" >plugins/kit-ci/skills/lighthouse-ci/new-untracked.md; planted "an untracked file in a plugin counts as a change" 1 "plugins/kit-ci changed since its base"
echo "a new sentence" >>"$skill"; bump kit-ci 0.0.1; planted "a version that goes down"         1 "plugins/kit-ci: version went from .* down to 0\.0\.1"
echo "a new sentence" >>"$skill"; bump kit-ci 9.9;   planted "a version that isn't MAJOR.MINOR.PATCH" 1 "version '9\.9' isn't plain MAJOR\.MINOR\.PATCH"
echo "a new sentence" >>"$skill"; bump kit-ci 9.9.9-beta; planted "a pre-release suffix"         1 "isn't plain MAJOR\.MINOR\.PATCH"
echo "more docs" >>README.md;                      planted "a change outside plugins/ needs no bump" 0 'kit checks passed'
echo "a new sentence" >>"$skill"; rm "plugins/kit-ci/.claude-plugin/plugin.json"
planted "a changed plugin whose manifest is gone"       1 "plugins/kit-ci changed but .* is missing"
# A committed, unbumped change: caught against origin/main, and against KIT_BASE.
echo "a new sentence" >>"$skill"; git commit -qam "an unbumped change"
t "a committed change without a bump"                   1 "plugins/kit-ci changed since its base" check
t "KIT_BASE names the commit to compare with"           1 "plugins/kit-ci changed since its base" check KIT_BASE=HEAD~1
t "KIT_BASE at the current commit: nothing changed"     0 'kit checks passed'                     check KIT_BASE=HEAD
t "a KIT_BASE that isn't a commit"                      1 "KIT_BASE nonsense isn't a commit"      check KIT_BASE=nonsense
t "an all-zero KIT_BASE falls back to origin/main"      1 "plugins/kit-ci changed since its base" check KIT_BASE=0000000000000000000000000000000000000000
git reset -q --hard origin/main
git remote rename origin elsewhere
t "no origin/main, locally: a warning"                  0 "version-bump check skipped: no origin/main" check
t "no origin/main, on GitHub Actions: an error"         1 "version-bump check can't run: no origin/main" check GITHUB_ACTIONS=true FORBIDDEN_TERMS_FILE="$T/terms"
git remote rename elsewhere origin
# During a merge of main into a branch (the pre-commit hook runs before the merge commit
# exists, so HEAD is still the branch's old tip), the base is where the commit being made
# leaves main. Main bumped kit-ci, the branch was cut, then main changed kit-ci again under
# that same version: merging it in needs no bump. Against the branch's old base it would.
start=$(git rev-parse HEAD)
echo "a new sentence" >>"$skill"; bump kit-ci 9.9.9; git commit -qam "main: a kit-ci change, bumped"
git switch -qc topic
echo "more docs" >>README.md; git commit -qam "topic: outside plugins/"
git switch -q main
echo "a second sentence" >>"$skill"; git commit -qam "main: another kit-ci change, same version"
git push -q origin main 2>/dev/null
git switch -q topic
git merge -q --no-commit --no-ff origin/main >/dev/null 2>&1
tn "mid-merge: main's own unbumped change, already on main, needs no bump" 0 "changed since its base but its version is still" check
t  "…mid-merge: and the check passes"                   0 'kit checks passed'                     check
git commit -qm "merge main into topic"
t  "after the mid-merge commit: the merge base with origin/main again, and it passes" 0 'kit checks passed' check
# The branch's own unbumped change to a plugin is still caught mid-merge: the base moves
# up to main, never past the branch's own commits.
git reset -q --hard HEAD~1
echo "a topic sentence" >>plugins/kit-ci/skills/watch-pr-ci/SKILL.md; git commit -qam "topic: an unbumped kit-ci change"
git merge -q --no-commit --no-ff origin/main >/dev/null 2>&1
t  "mid-merge: the branch's own unbumped plugin change still needs a bump" 1 "plugins/kit-ci changed since its base but its version is still 9\.9\.9" check
git merge --abort
# What's merged in isn't always main. An older branch merged into one level with main: the
# base is main's tip, from HEAD. Taken from MERGE_HEAD alone it would be where the older
# branch left main, before main's second kit-ci change.
git switch -qc older main~1; git commit -q --allow-empty -m "older: cut before main's second change"
git switch -qC topic main; git commit -q --allow-empty -m "topic: level with main"
git merge -q --no-commit --no-ff older >/dev/null 2>&1
t  "mid-merge: an older branch merged into one level with main needs no bump" 0 'kit checks passed' check
git merge --abort
# Two commits with main's files and none of its history.
git switch -qc lone "$(git commit-tree -m "lone" "main^{tree}")"
git merge -q --no-commit --no-ff --allow-unrelated-histories "$(git commit-tree -m "lone too" "main^{tree}")" >/dev/null 2>&1
t  "mid-merge: no history shared with main is an error that says so" 1 "version-bump check can't run: no merge base between origin/main and the merge in progress \(HEAD and MERGE_HEAD\)" check
git merge --abort
git switch -q main; git branch -qD topic older lone
git reset -q --hard "$start"; git push -qf origin main 2>/dev/null

# --- manifests and the marketplace ----------------------------------------------------------------
mj() { jq "$1" "$market" >"$T/m.tmp" && cat "$T/m.tmp" >"$market"; }
bump kit-ci 9.9.9   # the changelog entry too, then the manifest again on one line
jq -c . plugins/kit-ci/.claude-plugin/plugin.json >"$T/c.tmp" && cat "$T/c.tmp" >plugins/kit-ci/.claude-plugin/plugin.json
planted "a reformatted manifest still passes"           0 'kit checks passed'
jq '.name = "kit-cix"' plugins/kit-ci/.claude-plugin/plugin.json >"$T/c.tmp" && cat "$T/c.tmp" >plugins/kit-ci/.claude-plugin/plugin.json
planted "a manifest named differently from its directory" 1 "plugin.json: name must be 'kit-ci' \(found 'kit-cix'\)"
mj 'del(.plugins[] | select(.name == "kit-ci"))';  planted "a plugin the marketplace doesn't list"  1 "must list kit-ci exactly once, .* \(found: no entry\)"
mj '(.plugins[] | select(.name == "kit-ci")).source = "./plugins/kit-dev"'
planted "a marketplace entry with the wrong path"       1 "must list kit-ci exactly once, with source ./plugins/kit-ci"
mj '.plugins += [{"name": "kit-ci", "source": "./plugins/kit-dev"}]'
planted "a name listed twice"                           1 "must list kit-ci exactly once"
mj '.plugins += [{"name": "kit-ghost", "source": "./plugins/kit-ghost"}]'
planted "an entry for a plugin that doesn't exist"      1 "lists 'kit-ghost' at ./plugins/kit-ghost, which isn't a plugin"
mj '.plugins += [{"source": "./plugins/kit-ci"}]'; planted "an entry with no name"                  1 "every entry has a name"
mj '.plugins += [{"name": "elsewhere", "source": {"source": "github", "repo": "o/r"}}]'
planted "an entry hosted elsewhere is left to the CLI"  0 'kit checks passed'
echo '{' >"$market";                               planted "a marketplace that isn't JSON"      1 "needs a plugins list"

# --- missing tools ----------------------------------------------------------------------------------
t "no shellcheck or claude, locally: warnings"          0 "shellcheck not found: skipping"        check
t "…and the claude one"                                 0 "claude not found: skipping"            check
t "with CI set, a missing tool is an error"             1 "shellcheck not found; CI must run this check" check CI=true
t "no actionlint, locally: a warning"                   0 "actionlint not found: skipping actionlint on 1 workflow" check
t "…with CI set: an error"                              1 "actionlint not found; CI must run this check" check CI=true
# With actionlint on the PATH (CI installs it; locally these cases are skipped without it).
al=$(type -P actionlint || true)
if [ -n "$al" ]; then
	mkdir -p "$T/bin-al"
	for tool in "$T"/bin/*; do ln -s "$(readlink "$tool")" "$T/bin-al/$(basename "$tool")"; done
	ln -s "$al" "$T/bin-al/actionlint"
	t "the workflow as it is passes actionlint"         0 "✔ actionlint: 1 workflow" check PATH="$T/bin-al"
	edit .github/workflows/ci.yml 's/^    runs-on: ubuntu-latest$/    runs_on: ubuntu-latest/'
	planted "a workflow GitHub couldn't parse fails"    1 "actionlint found problems" PATH="$T/bin-al"
	printf 'name: New\non: push\njobs:\n  a:\n    steps:\n      - run: echo hi\n' >.github/workflows/new.yaml
	planted "…and so does a new workflow file, not yet committed" 1 'new\.yaml:.*runs-on' PATH="$T/bin-al"
elif [ -n "${CI:-}" ]; then
	echo "  ✘ these cases need actionlint"; exit 2
else
	echo "  ⚠ the actionlint cases are skipped: actionlint isn't installed"
fi
# ShellCheck covers the eval fixtures (the CLI runs them with bash, as the user).
sc=$(type -P shellcheck || true)
if [ -n "$sc" ]; then
	mkdir -p "$T/bin-sc"
	for tool in "$T"/bin/*; do ln -s "$(readlink "$tool")" "$T/bin-sc/$(basename "$tool")"; done
	ln -s "$sc" "$T/bin-sc/shellcheck"
	fixture=$(find evals -name fixture.sh | head -1)
	[ -n "$fixture" ] || _report FAIL "fixture: no evals/*/fixture.sh in the copy" "the cross-plugin suite has moved; update the case"
	printf 'echo $unquoted\n' >>"$fixture"
	planted "a ShellCheck problem in a cross-plugin eval fixture fails" 1 "evals/.*fixture\.sh" PATH="$T/bin-sc"
elif [ -n "${CI:-}" ]; then
	echo "  ✘ these cases need shellcheck"; exit 2
else
	echo "  ⚠ the ShellCheck case is skipped: shellcheck isn't installed"
fi
t "no jq, locally: the checks that need it are skipped" 0 "jq not found: skipping the version-bump check" check PATH="$T/bin-nojq"
t "no jq, with CI set: an error"             1 "jq not found; CI must run this check" check CI=true PATH="$T/bin-nojq"

# --- this suite is part of check.sh -------------------------------------------------------------------
printf '#!/usr/bin/env bash\necho "  planted failure"; exit 1\n' >scripts/tests/zz-planted.test.sh
t "check.sh runs the script tests, and fails with them" 1 "script tests failed" check KIT_SKIP_SCRIPT_TESTS= KIT_TESTS_ONLY=zz-planted
t "KIT_SKIP_SCRIPT_TESTS leaves them out"               0 'kit checks passed'   check
# --fast: everything but the script tests, for the pre-commit hook. The planted failing
# test file is still there, so a --fast that ran the tests would fail.
fast() { # [VAR=value...]: the copy's check.sh --fast, with the script tests not switched off
	env -i HOME="$T" PATH="$T/bin" FORBIDDEN_TERMS_FILE="$T/terms" KIT_TESTS_ONLY=zz-planted \
		GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 "$@" scripts/check.sh --fast
}
t "--fast leaves the script tests out, and says so"     0 '^ℹ script tests skipped \(--fast\): the full check runs them' fast
t "…--fast: its last line says what it left out"                0 '^✔ kit checks passed \(--fast: without the script tests\)$' fast
tn "…which the full check's last line, without --fast, doesn't say"      0 'without the script tests' check
t "--fast where CI is set is an error: CI runs the whole check" 1 '^✘ --fast leaves out the script tests, and CI must run them' fast CI=true
printf 'no frontmatter here\n' >plugins/kit-dev/skills/work-step/SKILL.md
t "--fast still runs the rest: a skill with no frontmatter fails" 1 'plugins/kit-dev/skills/work-step/SKILL\.md: missing frontmatter' fast
tn "…--fast: with no green line"                        1 'kit checks passed'   fast
unknown_flag() { env -i HOME="$T" PATH="$T/bin" scripts/check.sh --quick; }
t "an argument that isn't --fast: exit 2, before any check" 2 '^usage: check\.sh \[--fast\]$' unknown_flag
restore

# --- review: the fixture check reads only the profile, and changelogs are history ------------------
fx=$(find evals -name fixture.sh | sort | head -1)   # the root suite: no version to bump
printf '%s\n' "cat >docs-plan.md <<'PLAN'" '## Phase 2' '- **Owner:** nobody' 'PLAN' >>"$fx"
planted "a fixture's other Markdown files aren't the profile" 0 'kit checks passed'
bump kit-dev 9.9.9
printf '%s\n' '- `work-step` step 99 used to do this.' >>plugins/kit-dev/CHANGELOG.md
planted "a changelog may cite a step that's gone"       0 'kit checks passed'

done_testing
