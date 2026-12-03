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
# The id harvest-scan.sh gives this source: from the path as written in the sources file.
id=$(state_id "$T/alpha")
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
base_line() { head -1 "$patch"; }
t  "…and names the commit it was made against"      0 "^# base: $(git -C "$T/alpha" rev-parse origin/main) \\(origin/main\\), [0-9]{4}-[0-9]{2}-[0-9]{2}$" base_line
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
# The same decisions as before, by date: each is found as already applied.
decide "2026-11-21|deferred|autodiscovery|"
t  "an applied report has nothing left to change"   0 'nothing to change'  "$clean"
t  "…its decisions are found as already applied"    0 "decision line 2 \\(2026-11-21 'autodiscovery'\\): already applied \\(KC-4 \\[deferred\\]\\)" "$clean"
no_patch() { "$clean" >/dev/null; [ -e "$patch" ] && echo there || echo "no patch"; }
t  "…and leaves no patch behind"                    0 '^no patch$'         no_patch

# --- review cases ---------------------------------------------------------------------------------
new_repo beta
printf '%s\n' "$T/beta/" >"$HARVEST_SOURCES"   # written with a trailing slash
bid=$(state_id "$T/beta/")
bdec=$HARVEST_STATE_DIR/$bid.decisions bpatch=$HARVEST_STATE_DIR/$bid.patch
bapplied() {
	rm -rf "$T/bapply" && mkdir -p "$T/bapply/.claude"
	git -C "$T/beta" show origin/main:.claude/project-profile.md >"$T/bapply/.claude/project-profile.md"
	(cd "$T/bapply" && git apply "$bpatch") && cat "$T/bapply/.claude/project-profile.md"
}
printf '2026-11-21\tdeferred\tautodiscovery\t\n' >"$bdec"
t  "a source written with a trailing slash still finds its decisions" 0 'patch:' "$clean"
# The user's git config mustn't change the patch's paths.
printf '[diff]\n\tmnemonicPrefix = true\n\tnoprefix = true\n' >"$T/gitconfig"
user_config() { GIT_CONFIG_GLOBAL=$T/gitconfig "$clean" >/dev/null && bapplied; }
t  "a user's diff.mnemonicPrefix or noprefix doesn't break the patch" 0 '^- KC-4 \[deferred\]' user_config
# A failing run removes an earlier run's patch.
printf 'KC-99\tdeferred\tnowhere\t\n' >"$bdec"
"$clean" >/dev/null 2>&1; [ -e "$bpatch" ] || cp /dev/null "$bpatch"
mv "$T/beta/.git" "$T/beta/.git.off"
stale() { "$clean" >/dev/null 2>&1; [ -e "$bpatch" ] && echo "stale patch" || echo "removed"; }
t  "a run that fails leaves no earlier patch behind" 0 '^removed$'        stale
mv "$T/beta/.git.off" "$T/beta/.git"
# A profile without Browser or CI, whose Test section ends in a label with sub-bullets,
# with a malformed KC-9, a covered lesson with an abbreviation and no summary, and one
# with no full stop at all.
awk '/^## (Browser|CI)/ { skip = 1; next } /^## / { skip = 0 } !skip' "$T/beta/.claude/project-profile.md" \
	| awk '{ print } /^- \*\*Test locations:\*\*/ { print "  - unit: next to the source"; print "  - e2e: tests/e2e" }' \
	| grep -v '^- \*\*Mutation testing:\*\*' >"$T/p.md"
printf -- '- KC-9 [wip] 2026-11-26 (x): an unknown status.\n- 2026-11-27 (new): Use a scoped run, e.g. a filter, before pushing. Evidence: PR #7.\n- 2026-11-28 (new): no full stop here; Evidence: PR #8\n' >>"$T/p.md"
cp "$T/p.md" "$T/beta/.claude/project-profile.md"
git -C "$T/beta" commit -qam "drift" && git -C "$T/beta" push -q origin main 2>/dev/null
printf '2026-11-27\tcovered kit#30\tscoped run\t\n2026-11-28\tcovered kit#30\tno full stop\t\n' >"$bdec"
"$clean" >/dev/null 2>&1
order() { bapplied | grep -n '^## \(Browser\|CI\|Dependencies\)$' | cut -d: -f2 | tr '\n' ' '; }
t  "two missing sections keep the template's order" 0 '^## Browser ## CI ## Dependencies $' order
subs() { bapplied | grep -A3 '^- \*\*Test locations:\*\*' | tr '\n' '|'; }
t  "a missing label goes after a label's sub-bullets" 0 '^- \*\*Test locations:\*\*[^|]*\|  - unit: next to the source\|  - e2e: tests/e2e\|- \*\*[A-Za-z ]+:\*\* <!-- TODO' subs
t  "an abbreviation doesn't end the summary"        0 '^- KC-[0-9]+ \[covered kit#30\] 2026-11-27 \(new\): Use a scoped run, e\.g\. a filter, before pushing\.$' bapplied
t  "no full stop: the summary still drops Evidence" 0 '^- KC-[0-9]+ \[covered kit#30\] 2026-11-28 \(new\): no full stop here$' bapplied
t  "a malformed line's KC-9 isn't handed out again" 0 '^- KC-10 ' bapplied
tn "…so no line becomes KC-9"                       0 '^- KC-9 \[open\]'  bapplied
# A profile with no Kit candidates section at all gets it, with its comment.
awk '/^## Kit candidates/ { exit } { print }' "$T/beta/.claude/project-profile.md" >"$T/p.md"
cp "$T/p.md" "$T/beta/.claude/project-profile.md"
git -C "$T/beta" commit -qam "no candidates section" && git -C "$T/beta" push -q origin main 2>/dev/null
printf 'KC-1\tdeferred\tnothing here\t\n' >"$bdec"
"$clean" >/dev/null 2>&1
kc_section() { bapplied | sed -n '/^## Kit candidates/,$p' | tr '\n' '|'; }
t  "a missing Kit candidates section comes with its comment and 'none yet'" 0 '^## Kit candidates\|\|<!--.*KC-<n>.*-->\|\|none yet' kc_section
printf '%s\n' "$T/alpha" >"$HARVEST_SOURCES"

# --- setup ----------------------------------------------------------------------------------------
rm -f "$decisions"
t  "no decisions files: says to run a harvest first" 0 'No decisions files in' "$clean"
printf '%s\n' "$T/not-a-repo" >"$T/sources2"; mkdir -p "$T/not-a-repo"
printf 'KC-1\tdeferred\t\t\n' >"$HARVEST_STATE_DIR/$(state_id "$T/not-a-repo").decisions"
not_repo() { HARVEST_SOURCES=$T/sources2 "$clean"; }
t  "a source that isn't a git repo"                 1 'not a git repo'     not_repo
t  "--pr needs a number"                            2 'usage'              "$clean" --pr x
t  "an unknown argument"                            2 'usage'              "$clean" --nope

done_testing
