#!/usr/bin/env bash
# Cases for scripts/harvest-cleanup.sh, against throwaway source repos with remotes.
# The sources and state files are moved into the scratch directory (HARVEST_SOURCES,
# HARVEST_STATE_DIR), so the kit's real ones are never read or written.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
clean=$KIT/scripts/harvest-cleanup.sh
if ! command -v python3 >/dev/null; then
	if [ -n "${CI:-}" ]; then echo "  ✘ these cases need python3"; exit 2; fi
	echo "  ⚠ skipped: these cases need python3"; exit 0
fi
# shellcheck source=scripts/lib/repo.sh
. "$KIT/scripts/lib/repo.sh"

export HARVEST_SOURCES=$T/sources HARVEST_STATE_DIR=$T/state
mkdir -p "$HARVEST_STATE_DIR"
template=$KIT/plugins/kit-dev/skills/project-profile/template.md

# A profile: the template's sections, minus one line, with an older Kit candidates
# comment and these candidate lines.
profile() {
	awk '/^## Kit candidates/ { exit } { print }' "$template" | grep -v '^- \*\*Scoped runs:\*\*'
	cat <<'EOF'
## Kit candidates

<!--
Format: - YYYY-MM-DD (<kit skill, or "new">): <lesson>. Evidence: <commit/PR>
-->

- KC-2 [open] 2026-11-20 (kit-dev:run-locally): an ID'd line. Evidence: PR #1.
- 2026-11-21 (kit-ci:lighthouse-ci): **Autodiscovery stops at 5 pages.** It doesn't warn. Evidence: PR #2.
- 2026-11-22 (new): an authorization matrix skill,
  wrapped onto a second line. Evidence: PR #3.
- 2026-11-23 (new): a framework-only trick. Evidence: PR #4.
- 2026-11-24 (kit-testing:playwright-e2e): left open. Evidence: PR #5.
- KC-2 [open] 2026-11-25 (kit-ci:watch-pr-ci): the same ID from another branch.
- an undated line
EOF
}
new_repo() { # <name>
	git init -q --bare "$T/$1.git"
	git init -q -b main "$T/$1"
	mkdir -p "$T/$1/.claude"
	profile >"$T/$1/.claude/project-profile.md"
	git -C "$T/$1" add -A && git -C "$T/$1" commit -qm start
	git -C "$T/$1" remote add origin "$T/$1.git" && git -C "$T/$1" push -q origin main 2>/dev/null
	git -C "$T/$1" remote set-head origin main
}
new_repo alpha
printf '%s\n' "$T/alpha" >"$HARVEST_SOURCES"
id=$(state_id "$(cd "$T/alpha" && pwd -P)")
decisions=$HARVEST_STATE_DIR/$id.decisions
patch=$HARVEST_STATE_DIR/$id.patch
decide() { printf '%s\n' "# decisions" "$@" | tr '|' '\t' >"$decisions"; }
# applied: the base profile with the patch applied, in a scratch copy.
applied() {
	rm -rf "$T/apply" && mkdir -p "$T/apply/.claude"
	git -C "$T/alpha" show origin/main:.claude/project-profile.md >"$T/apply/.claude/project-profile.md"
	(cd "$T/apply" && git apply "$patch") && cat "$T/apply/.claude/project-profile.md"
}

# --- the main run ---------------------------------------------------------------------------
decide "2026-11-21|covered kit#30|autodiscovery|" \
	"2026-11-22|deferred|authorization matrix|" \
	"2026-11-23|declined|framework-only|" \
	"KC-2|covered kit#30|an ID'd line|Shrunk by its summary."
head_before=$(git -C "$T/alpha" rev-parse HEAD)
t  "a run with decisions writes a patch"            0 "patch: $HARVEST_STATE_DIR/.*\\.patch" "$clean"
t  "…which applies to the base branch"              0 '^## Kit candidates$' applied
t  "a covered line shrinks to its summary"          0 '^- KC-2 \[covered kit#30\] 2026-11-20 \(kit-dev:run-locally\): Shrunk by its summary\.$' applied
t  "…or to its first sentence, marks and all"       0 '^- KC-4 \[covered kit#30\] 2026-11-21 \(kit-ci:lighthouse-ci\): \*\*Autodiscovery stops at 5 pages\.\*\*$' applied
t  "a deferred line keeps its evidence, on one line" 0 '^- KC-5 \[deferred\] 2026-11-22 \(new\): an authorization matrix skill, wrapped onto a second line\. Evidence: PR #3\.$' applied
tn "…and its second line is gone"                   0 '^  wrapped onto a second line' applied
t  "a declined line keeps its evidence"             0 '^- KC-6 \[declined\] 2026-11-23 \(new\): a framework-only trick\. Evidence: PR #4\.$' applied
t  "an undecided older line gets the next ID, open" 0 '^- KC-7 \[open\] 2026-11-24 \(kit-testing:playwright-e2e\): left open\. Evidence: PR #5\.$' applied
t  "a duplicate ID: the later-dated line is renumbered" 0 '^- KC-3 \[open\] 2026-11-25 \(kit-ci:watch-pr-ci\): the same ID from another branch\.$' applied
t  "…and the run says so"                           0 'KC-2 was used twice: the 2026-11-25 line becomes KC-3' "$clean"
t  "a malformed line is left as it is"              0 '^- an undated line$' applied
t  "…reported"                                      0 '1 malformed line\(s\) in Kit candidates left' "$clean"
t  "the older comment becomes the template's"       0 'KC-<n> \[<status>\]' applied
tn "…and the old one is gone"                       0 'Format: - YYYY-MM-DD' applied
t  "a template line the profile lacks is added, TODO" 0 '^- \*\*Scoped runs:\*\* <!-- TODO:' applied
tn "…no other template line is added twice"         0 'Baseline \(all gates\):.*TODO' applied
untouched() { [ "$(git -C "$T/alpha" rev-parse HEAD)" = "$head_before" ] && [ -z "$(git -C "$T/alpha" status --short)" ] && echo untouched; }
t  "the source repo itself is never changed"        0 '^untouched$'        untouched

# --- decisions that can't be applied ------------------------------------------------------------
decide "2026-11-21|covered kit#30|no such words|" "KC-2|deferred|not this lesson|"
t  "words that match no line: reported, exit 1"     1 "decision line 2 \\(2026-11-21 'no such words'\\): no such line on the base branch" "$clean"
t  "an ID whose lesson changed: reported, not applied" 1 "decision line 3 \\(KC-2 'not this lesson'\\): no such line" "$clean"
tn "…so KC-2 isn't marked deferred"                 0 '^- KC-2 \[deferred\]' applied
decide "2026-11-2|deferred|x|"
t  "a key that isn't KC-n or a date"                1 'the key must be KC-n or a YYYY-MM-DD date' "$clean"
decide "2026-11-21|deferred||"
t  "a date with no words"                           1 'an older line needs words from its lesson' "$clean"
decide "KC-2|deferred||"
t  "an ID used twice, with no words to pick one"    1 'matches 2 lines; give more words' "$clean"
decide "KC-2|deferred|another branch|"
t  "…words pick the right one"                      0 'patch:'             "$clean"
t  "…and only that line is decided"                 0 '^- KC-3 \[deferred\] 2026-11-25' applied
decide "2026-11-21|maybe|autodiscovery|"
t  "an unknown status"                              1 "unknown status 'maybe'" "$clean"
decide "2026-11-21|covered|autodiscovery|"
t  "'covered' without --pr"                         1 "'covered' needs the kit PR" "$clean"
with_pr() { "$clean" --pr 41 >/dev/null && applied; }
t  "…with --pr it's covered by that PR"             0 '^- KC-4 \[covered kit#41\] 2026-11-21' with_pr
decide "2026-11-21|deferred|autodiscovery|" "2026-11-21|declined|5 pages|"
t  "two decisions for one line: the second is refused" 1 'that line already has a decision \(deferred\)' "$clean"

# --- branches, sections, and nothing to do -----------------------------------------------------------
decide "2026-11-21|deferred|autodiscovery|"
git -C "$T/alpha" switch -q -c feature
printf -- '- 2026-11-30 (new): only on a feature branch. Evidence: PR #9.\n' >>"$T/alpha/.claude/project-profile.md"
git -C "$T/alpha" commit -qam "feature line"
on_base() { "$clean" >/dev/null; applied; }
tn "the patch is made against the default branch, not the checkout" 0 'only on a feature branch' on_base
git -C "$T/alpha" switch -q main
# A profile missing a whole template section, and with no comment under Kit candidates.
awk '/^## Browser/ { skip = 1; next } /^## / { skip = 0 } !skip' "$T/alpha/.claude/project-profile.md" \
	| awk '/^<!--$/ && seen_kc { c = 1 } c && /^-->$/ { c = 0; next } c { next } /^## Kit candidates/ { seen_kc = 1 } { print }' >"$T/p.md"
cp "$T/p.md" "$T/alpha/.claude/project-profile.md"
git -C "$T/alpha" commit -qam "no Browser section, no comment" && git -C "$T/alpha" push -q origin main 2>/dev/null
t  "a missing section is added, with its lines"     0 'template: added section Browser \([0-9]+ line\(s\), TODO\)' "$clean"
t  "…before the next section the profile has"       0 '^## Browser$' applied
section_order() { applied | grep -n '^## \(Browser\|CI\)$' | tr '\n' ' '; }
t  "…in the template's order"                       0 '^[0-9]+:## Browser [0-9]+:## CI $' section_order
t  "a missing comment is added"                     0 'Kit candidates: added the format comment' "$clean"
# Once everything is applied, there's nothing to do.
"$clean" >/dev/null && applied >"$T/final.md"
cp "$T/final.md" "$T/alpha/.claude/project-profile.md"
git -C "$T/alpha" commit -qam "applied" && git -C "$T/alpha" push -q origin main 2>/dev/null
decide "KC-4|deferred|autodiscovery|"
t  "an applied report has nothing left to change"   0 'nothing to change'  "$clean"
no_patch() { "$clean" >/dev/null; [ -e "$patch" ] && echo there || echo "no patch"; }
t  "…and leaves no patch behind"                    0 '^no patch$'         no_patch

# --- setup ----------------------------------------------------------------------------------------
rm -f "$decisions"
t  "no decisions files: says to run a harvest first" 0 'No decisions files in' "$clean"
printf '%s\n' "$T/not-a-repo" >"$T/sources2"; mkdir -p "$T/not-a-repo"
not_repo() { HARVEST_SOURCES=$T/sources2 "$clean"; }
t  "a source that isn't a git repo"                 1 'not a git repo'     not_repo
t  "--pr needs a number"                            2 'usage'              "$clean" --pr x
t  "an unknown argument"                            2 'usage'              "$clean" --nope

done_testing
