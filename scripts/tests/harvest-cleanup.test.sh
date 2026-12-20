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
prof=.claude/project-profile.md
file=.claude/kit-candidates.md

# A profile from before the candidates had their own file: the template's sections,
# minus one line, then the old Kit candidates section with its comment and these lines.
profile() {
	grep -v '^- \*\*Scoped runs:\*\*' "$template"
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
	profile >"$T/$1/$prof"
	git -C "$T/$1" add -A && git -C "$T/$1" commit -qm start
	git -C "$T/$1" remote add origin "$T/$1.git" && git -C "$T/$1" push -q origin main 2>/dev/null
	git -C "$T/$1" remote set-head origin main
}
# push <name> <message>: commit everything and push main.
push() { git -C "$T/$1" add -A && git -C "$T/$1" commit -qm "$2" && git -C "$T/$1" push -q origin main 2>/dev/null; }
# apply_to <name>: the base branch's two files with that source's patch applied, in a
# scratch copy ($T/apply). Fails if the patch doesn't apply.
apply_to() {
	local f
	rm -rf "$T/apply" && mkdir -p "$T/apply/.claude"
	for f in "$prof" "$file"; do
		! git -C "$T/$1" cat-file -e "origin/main:$f" 2>/dev/null || git -C "$T/$1" show "origin/main:$f" >"$T/apply/$f"
	done
	(cd "$T/apply" && git apply "$HARVEST_STATE_DIR/$(state_id "$T/$1").patch")
}
new_repo alpha
printf '%s\n' "$T/alpha" >"$HARVEST_SOURCES"
# The id harvest-scan.sh gives this source: from the path as written in the sources file.
id=$(state_id "$T/alpha")
decisions=$HARVEST_STATE_DIR/$id.decisions
patch=$HARVEST_STATE_DIR/$id.patch
decide() { printf '%s\n' "# decisions" "$@" | tr '|' '\t' >"$decisions"; }
# applied: alpha's candidates file after the patch; applied_profile: its profile.
applied() { apply_to alpha && cat "$T/apply/$file"; }
applied_profile() { apply_to alpha && cat "$T/apply/$prof"; }

# --- the main run: decisions, and the move out of the profile ---------------------------------
decide "2026-11-21|covered kit#30|autodiscovery|" \
	"2026-11-22|deferred|authorization matrix|" \
	"2026-11-23|declined|framework-only|" \
	"KC-2|covered kit#30|an ID'd line|Shrunk by its summary."
head_before=$(git -C "$T/alpha" rev-parse HEAD)
t  "a run with decisions writes a patch"            0 "patch: $HARVEST_STATE_DIR/.*\\.patch" "$clean"
t  "…which applies to the base branch"              0 '^# Kit candidates$' applied
base_line() { head -1 "$patch"; }
t  "…and names the commit it was made against"      0 "^# base: $(git -C "$T/alpha" rev-parse origin/main) \\(origin/main\\), [0-9]{4}-[0-9]{2}-[0-9]{2}$" base_line
t  "the profile's section moves to a new candidates file" 0 'Kit candidates: 7 line\(s\) moved from the profile to \.claude/kit-candidates\.md' "$clean"
new_file_header() { grep '^diff --git .*kit-candidates' "$patch"; }
t  "…named by its repo path on both sides of the patch header" 0 '^diff --git a/\.claude/kit-candidates\.md b/\.claude/kit-candidates\.md$' new_file_header
t  "…created from the template"                     0 'kit-candidates\.md: created from the template' "$clean"
t  "…with the template's format comment"            0 'KC-<n> \[<status>\]' applied
tn "…and not the profile's older one"               0 'Format: - YYYY-MM-DD' applied
tn "…nor the template's 'none yet'"                 0 '^none yet$'        applied
tn "the profile loses the section"                  0 'Kit candidates'    applied_profile
tn "…its lines"                                     0 'KC-|2026-11-2|an undated line' applied_profile
tn "…and its comment"                               0 'Format: - YYYY-MM-DD' applied_profile
profile_end() { applied_profile | tail -1; }
t  "…and ends on its last line, with one newline"   0 '^- \*\*Report:\*\*' profile_end
t  "a covered line shrinks to its summary"          0 '^- KC-2 \[covered kit#30\] 2026-11-20 \(kit-dev:run-locally\): Shrunk by its summary\.$' applied
t  "…or to its first sentence, marks and all"       0 '^- KC-4 \[covered kit#30\] 2026-11-21 \(kit-ci:lighthouse-ci\): \*\*Autodiscovery stops at 5 pages\.\*\*$' applied
t  "a deferred line keeps its evidence, on one line" 0 '^- KC-5 \[deferred\] 2026-11-22 \(new\): an authorization matrix skill, wrapped onto a second line\. Evidence: PR #3\.$' applied
tn "…and its second line is gone"                   0 '^  wrapped onto a second line' applied
t  "a declined line keeps its evidence"             0 '^- KC-6 \[declined\] 2026-11-23 \(new\): a framework-only trick\. Evidence: PR #4\.$' applied
t  "an undecided older line gets the next ID, open" 0 '^- KC-7 \[open\] 2026-11-24 \(kit-testing:playwright-e2e\): left open\. Evidence: PR #5\.$' applied
t  "a duplicate ID: the later-dated line is renumbered" 0 '^- KC-3 \[open\] 2026-11-25 \(kit-ci:watch-pr-ci\): the same ID from another branch\.$' applied
t  "…and the run says so"                           0 'KC-2 was used twice: the 2026-11-25 line becomes KC-3' "$clean"
t  "a malformed line moves as it is"                0 '^- an undated line$' applied
t  "…reported"                                      0 '1 malformed line\(s\) moved as written' "$clean"
tn "…not as 'left as they are'"                     0 'left as they are'   "$clean"
t  "a patch that moves the section says which kit-dev the repo needs first" 0 "it moves Kit candidates out of the profile: first make sure this repo.s kit-dev is 1\\.0\\.0 or later" "$clean"
moved_order() { applied | grep -E '^- (KC-[0-9]+|an undated)' | sed -E 's/^- (KC-[0-9]+|an undated).*/\1/' | tr '\n' ' '; }
t  "the lines keep the order they had in the profile" 0 '^KC-2 KC-4 KC-5 KC-6 KC-7 KC-3 an undated $' moved_order
t  "a template line the profile lacks is added, TODO" 0 '^- \*\*Scoped runs:\*\* <!-- TODO:' applied_profile
tn "…no other template line is added twice"         0 'Baseline \(all gates\):.*TODO' applied_profile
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
printf -- '- 2026-11-30 (new): only on a feature branch. Evidence: PR #9.\n' >>"$T/alpha/$prof"
git -C "$T/alpha" commit -qam "feature line"
on_base() { "$clean" >/dev/null; applied; }
tn "the patch is made against the default branch, not the checkout" 0 'only on a feature branch' on_base
git -C "$T/alpha" switch -q main
# A profile missing a whole template section.
awk '/^## Browser/ { skip = 1; next } /^## / { skip = 0 } !skip' "$T/alpha/$prof" >"$T/p.md"
cp "$T/p.md" "$T/alpha/$prof"
push alpha "no Browser section"
t  "a missing section is added, with its lines"     0 'template: added section Browser \([0-9]+ line\(s\), TODO\)' "$clean"
t  "…before the next section the profile has"       0 '^## Browser$' applied_profile
section_order() { applied_profile | grep -n '^## \(Browser\|CI\)$' | tr '\n' ' '; }
t  "…in the template's order"                       0 '^[0-9]+:## Browser [0-9]+:## CI $' section_order
# Once everything is applied, there's nothing to do.
"$clean" >/dev/null && apply_to alpha
cp "$T/apply/$prof" "$T/alpha/$prof"; cp "$T/apply/$file" "$T/alpha/$file"
push alpha "applied"
# The same decisions as before, by date: each is found as already applied.
decide "2026-11-21|deferred|autodiscovery|"
t  "an applied report has nothing left to change"   0 'nothing to change'  "$clean"
t  "…its decisions are found as already applied"    0 "decision line 2 \\(2026-11-21 'autodiscovery'\\): already applied \\(KC-4 \\[deferred\\]\\)" "$clean"
no_patch() { "$clean" >/dev/null; [ -e "$patch" ] && echo there || echo "no patch"; }
t  "…and leaves no patch behind"                    0 '^no patch$'         no_patch
# A repo that has moved: a decision changes the file, and the profile isn't in the patch.
decide "KC-7|declined|left open|"
t  "a moved repo: a decision is applied in the candidates file" 0 'KC-7 → KC-7 \[declined\]' "$clean"
t  "…in place"                                      0 '^- KC-7 \[declined\] 2026-11-24 \(kit-testing:playwright-e2e\): left open\. Evidence: PR #5\.$' applied
patch_files() { "$clean" >/dev/null; grep -c '^diff --git' "$patch"; grep '^diff --git' "$patch"; }
t  "…and the patch touches that file only"          0 '^1$'                patch_files
tn "…with no word about kit-dev: nothing moves"     0 'kit-dev is 1\.0\.0' "$clean"
printf -- '- a stray line in the file\n' >>"$T/alpha/$file"; push alpha "a stray line"
t  "malformed lines already in the file (the moved one, and this) are left as they are" 0 '2 malformed line\(s\) in Kit candidates left as they are' "$clean"
tn "…and isn't said to have moved"                  0 'moved as written'   "$clean"
tn "…not the profile"                               0 'project-profile'    patch_files
rm -f "$decisions"
t  "a moved repo with no decisions is left alone"   0 'No decisions files in .*, and no source with Kit candidates still in its profile' "$clean"
tn "…with no section for it in the output"          0 '#### alpha'         "$clean"

# --- review cases ---------------------------------------------------------------------------------
new_repo beta
printf '%s\n' "$T/beta/" >"$HARVEST_SOURCES"   # written with a trailing slash
bid=$(state_id "$T/beta/")
bdec=$HARVEST_STATE_DIR/$bid.decisions bpatch=$HARVEST_STATE_DIR/$bid.patch
# The patch is found by the id of the path as written, trailing slash and all.
bapply() {
	rm -rf "$T/bapply" && mkdir -p "$T/bapply/.claude"
	local f
	for f in "$prof" "$file"; do
		! git -C "$T/beta" cat-file -e "origin/main:$f" 2>/dev/null || git -C "$T/beta" show "origin/main:$f" >"$T/bapply/$f"
	done
	(cd "$T/bapply" && git apply "$bpatch")
}
bapplied() { bapply && cat "$T/bapply/$file"; }
bprofile() { bapply && cat "$T/bapply/$prof"; }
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
awk '/^## (Browser|CI)/ { skip = 1; next } /^## / { skip = 0 } !skip' "$T/beta/$prof" \
	| awk '{ print } /^- \*\*Test locations:\*\*/ { print "  - unit: next to the source"; print "  - e2e: tests/e2e" }' \
	| grep -v '^- \*\*Mutation testing:\*\*' >"$T/p.md"
printf -- '- KC-9 [wip] 2026-11-26 (x): an unknown status.\n- 2026-11-27 (new): Use a scoped run, e.g. a filter, before pushing. Evidence: PR #7.\n- 2026-11-28 (new): no full stop here; Evidence: PR #8\n' >>"$T/p.md"
cp "$T/p.md" "$T/beta/$prof"
push beta "drift"
printf '2026-11-27\tcovered kit#30\tscoped run\t\n2026-11-28\tcovered kit#30\tno full stop\t\n' >"$bdec"
"$clean" >/dev/null 2>&1
order() { bprofile | grep -n '^## \(Browser\|CI\|Dependencies\)$' | cut -d: -f2 | tr '\n' ' '; }
t  "two missing sections keep the template's order" 0 '^## Browser ## CI ## Dependencies $' order
subs() { bprofile | grep -A3 '^- \*\*Test locations:\*\*' | tr '\n' '|'; }
t  "a missing label goes after a label's sub-bullets" 0 '^- \*\*Test locations:\*\*[^|]*\|  - unit: next to the source\|  - e2e: tests/e2e\|- \*\*[A-Za-z ]+:\*\* <!-- TODO' subs
t  "an abbreviation doesn't end the summary"        0 '^- KC-[0-9]+ \[covered kit#30\] 2026-11-27 \(new\): Use a scoped run, e\.g\. a filter, before pushing\.$' bapplied
t  "no full stop: the summary still drops Evidence" 0 '^- KC-[0-9]+ \[covered kit#30\] 2026-11-28 \(new\): no full stop here$' bapplied
t  "a malformed line's KC-9 isn't handed out again" 0 '^- KC-10 ' bapplied
tn "…so no line becomes KC-9"                       0 '^- KC-9 \[open\]'  bapplied
# A profile with no Kit candidates section, in a repo with no candidates file: neither
# is added.
awk '/^## Kit candidates/ { exit } { print }' "$T/beta/$prof" >"$T/p.md"
cp "$T/p.md" "$T/beta/$prof"
push beta "no candidates section"
printf 'KC-1\tdeferred\tnothing here\t\n' >"$bdec"
"$clean" >/dev/null 2>&1
tn "no section and no file: the profile doesn't get the section back" 0 'Kit candidates' bprofile
no_file() { bapply; [ -e "$T/bapply/$file" ] && echo "a file" || echo "no file"; }
t  "…and no empty candidates file is made"          0 '^no file$'          no_file

# --- the move: a file and a section together, sections in odd places, no decisions ------------------
# gamma has both: a candidates file with an out-of-date comment, and a profile section
# added on another branch, which reuses KC-2 and has an older line and an indented one.
new_repo gamma
printf '%s\n' "$T/gamma" >"$HARVEST_SOURCES"
gid=$(state_id "$T/gamma")
gdec=$HARVEST_STATE_DIR/$gid.decisions gpatch=$HARVEST_STATE_DIR/$gid.patch
gapply() {
	rm -rf "$T/gapply" && mkdir -p "$T/gapply/.claude"
	local f
	for f in "$prof" "$file"; do
		! git -C "$T/gamma" cat-file -e "origin/main:$f" 2>/dev/null || git -C "$T/gamma" show "origin/main:$f" >"$T/gapply/$f"
	done
	(cd "$T/gapply" && git apply "$gpatch")
}
gapplied() { gapply && cat "$T/gapply/$file"; }
gprofile() { gapply && cat "$T/gapply/$prof"; }
both() { # <the profile section's lines...>: the file below, plus a profile with that section
	cat >"$T/gamma/$file" <<'EOF'
# Kit candidates

<!--
An earlier wording of the format comment.
  - KC-<n> [<status>] YYYY-MM-DD (<target>): <lesson>
-->

- KC-1 [covered kit#30] 2026-11-01 (kit-dev:work-step): in the file already.
- KC-2 [open] 2026-11-10 (kit-dev:wrap-up): the file's own second line. Evidence: PR #2.
EOF
	{ cat "$template"; printf '\n## Kit candidates\n\n'; printf '%s\n' "$@"; } >"$T/gamma/$prof"
	push gamma "both"
}
# The section starts with an indented line that continues nothing, and its older line
# has a second paragraph after a blank line.
both '  an indented stray line' \
	'- KC-2 [open] 2026-11-12 (kit-ci:watch-pr-ci): the section reused the number. Evidence: PR #3.' \
	'- 2026-11-05 (new): an older line still in the profile.' \
	'' '  A second paragraph, after a blank line.'
t  "a source with no decisions file still gets the move" 0 'no decisions file: only the move out of the profile and the file.s format comment' "$clean"
t  "an ID used in the file and in the section is renumbered in the section" 0 'KC-2 was used twice \(in the profile and in the candidates file\): the 2026-11-12 line becomes KC-3' "$clean"
t  "…the file's line keeps it"                      0 '^- KC-2 \[open\] 2026-11-10 \(kit-dev:wrap-up\): the file.s own second line' gapplied
t  "…the section's gets the next free number"       0 '^- KC-3 \[open\] 2026-11-12 \(kit-ci:watch-pr-ci\): the section reused the number' gapplied
t  "with no decisions, an older line moves as written: no ID, no [open]" 0 '^- 2026-11-05 \(new\): an older line still in the profile\.' gapplied
t  "…with its second paragraph, on the same line: not stranded as a line of its own" 0 '^- 2026-11-05 \(new\): an older line still in the profile\. A second paragraph, after a blank line\.$' gapplied
tn "…and no line is called malformed for it"       0 '2 malformed'      "$clean"
tn "…so nothing an earlier harvest decided comes out open" 0 'KC-4'       gapplied
t  "…and the run says a harvest's decisions give it one" 0 "1 older-format line\\(s\\) keep no ID" "$clean"
t  "an indented stray line moves without its indent" 0 '^an indented stray line$' gapplied
gorder() { gapplied | grep -E '^(- KC-[0-9]+|- 2026|an indented)' | sed -E 's/^(- KC-[0-9]+|- 2026|an indented).*/\1/' | tr '\n' ' '; }
t  "the section's lines go after the file's, in their order" 0 '^- KC-1 - KC-2 an indented - KC-3 - 2026 $' gorder
t  "a comment that differs from the template's is replaced" 0 'kit-candidates\.md: replaced the format comment with the template.s' "$clean"
tn "…the earlier wording is gone"                   0 'An earlier wording' gapplied
t  "…the template's is there"                       0 'Never delete a line' gapplied
tn "the profile loses its section here too"         0 'Kit candidates'     gprofile
# The same ID on the same date: the file's line keeps it.
both '- KC-2 [open] 2026-11-10 (kit-ci:watch-pr-ci): same number, same day.'
"$clean" >/dev/null 2>&1
t  "on the same date, the file's line keeps the ID" 0 '^- KC-2 \[open\] 2026-11-10 \(kit-dev:wrap-up\)' gapplied
t  "…and the section's is renumbered"               0 '^- KC-3 \[open\] 2026-11-10 \(kit-ci:watch-pr-ci\): same number, same day\.$' gapplied
# A decision can name a line in either place.
both '- KC-5 [open] 2026-11-12 (new): decided while still in the profile. Evidence: PR #4.' \
	'- 2026-11-05 (new): an older line still in the profile.'
printf 'KC-5\tdeclined\tstill in the profile\t\nKC-2\tdeferred\town second line\t\n' >"$gdec"
"$clean" >/dev/null 2>&1
t  "a decision on a line still in the profile moves with it" 0 '^- KC-5 \[declined\] 2026-11-12 \(new\): decided while still in the profile\. Evidence: PR #4\.$' gapplied
t  "…and one on a line in the file is applied there" 0 '^- KC-2 \[deferred\] 2026-11-10 \(kit-dev:wrap-up\)' gapplied
t  "with decisions, an older line from the section continues the numbering" 0 '^- KC-6 \[open\] 2026-11-05 \(new\): an older line still in the profile\.$' gapplied
rm -f "$gdec"
# A covered line that names its local skill keeps the path when it shrinks.
both '- KC-8 [open] 2026-11-14 (new: kit-testing:authz-matrix): a matrix of role by procedure, with a guard test. Local skill: .claude/skills/authz-matrix/. Evidence: PR #9.' \
	'- KC-9 [open] 2026-11-14 (kit-dev:run-locally): check the port after stopping. Evidence: PR #10.'
printf 'KC-8\tcovered kit#60\trole by procedure\t\nKC-9\tcovered kit#60\tcheck the port\tCheck the port is free.\n' >"$gdec"
"$clean" >/dev/null 2>&1
t  "a covered line keeps the path of the local skill it named" 0 '^- KC-8 \[covered kit#60\] 2026-11-14 \(new: kit-testing:authz-matrix\): a matrix of role by procedure, with a guard test\. Local skill: \.claude/skills/authz-matrix/\.$' gapplied
t  "…and one that named none gets nothing added"     0 '^- KC-9 \[covered kit#60\] 2026-11-14 \(kit-dev:run-locally\): Check the port is free\.$' gapplied
rm -f "$gdec"
# A line the file already has, word for word (a hand move that stopped after the copy):
# the profile's copy goes with the section and isn't added again under a new number.
both "- KC-2 [open] 2026-11-10 (kit-dev:wrap-up): the file's own second line. Evidence: PR #2." \
	'- KC-7 [open] 2026-11-13 (new): only in the profile.'
t  "a line the file already has isn't moved again"  0 "KC-2: the candidates file has this line already; the profile.s copy isn.t moved again" "$clean"
tn "…nor renumbered as a duplicate"                 0 'was used twice'     "$clean"
copies() { gapplied | grep -c "the file's own second line"; }
t  "…so the file holds it once"                     0 '^1$'                copies
t  "…the line only the profile had still moves"     0 '^- KC-7 \[open\] 2026-11-13 \(new\): only in the profile\.$' gapplied
tn "…and the profile's section is gone"             0 'Kit candidates'     gprofile
# A file with no comment gets the template's, after its title.
printf '# Kit candidates\n\n- KC-1 [open] 2026-11-01 (new): a file with no comment.\n' >"$T/gamma/$file"
cp "$template" "$T/gamma/$prof"
push gamma "no comment"
printf 'KC-1\tdeferred\tno comment\t\n' >"$gdec"
t  "a candidates file with no comment gets the template's" 0 'kit-candidates\.md: added the format comment' "$clean"
head3() { gapplied | head -3 | tr '\n' '|'; }
t  "…after its title"                               0 '^# Kit candidates\|\|<!--\|$' head3
rm -f "$gdec"
# A section with nothing in it, in a repo with no file: the section goes, no file is made.
git -C "$T/gamma" rm -q "$file"
{ cat "$template"; printf '\n## Kit candidates\n\n<!--\nThe old comment.\n-->\n\nnone yet\n'; } >"$T/gamma/$prof"
push gamma "an empty section"
t  "an empty section is just removed"               0 "Kit candidates: the profile.s section had no lines; removed" "$clean"
tn "…from the profile"                              0 'Kit candidates|none yet|The old comment' gprofile
gno_file() { gapply; [ -e "$T/gapply/$file" ] && echo "a file" || echo "no file"; }
t  "…and no candidates file is made for it"         0 '^no file$'          gno_file
same_as_template() { gapply; cmp "$T/gapply/$prof" "$template" && echo same; }
t  "…leaving exactly the template"                  0 '^same$'             same_as_template
# A section of prose with no labels (Stack, before it had one): the missing line goes
# after the prose, past a blank line, not under the heading where the prose would
# continue the bullet.
{ awk '/^- \*\*Published formats:\*\*/ { print "A TypeScript app, prose only."; next } { print }' "$template"
	printf '\n## Kit candidates\n\nnone yet\n'; } >"$T/gamma/$prof"
push gamma "stack as prose"
"$clean" >/dev/null 2>&1
stack() { gprofile | awk '/^## Stack/ { on = 1; next } /^## / { on = 0 } on' | tr '\n' '|'; }
t  "a line missing from a section of prose goes after the prose" 0 '\|A TypeScript app, prose only\.\|\|- \*\*Published formats:\*\* <!-- TODO:[^|]*\|\|$' stack
tn "…not under the heading"                         0 '^\|- \*\*'          stack
# A section that only says it doesn't apply: it goes, and no file is made to hold the note.
{ cat "$template"; printf '\n## Kit candidates\n\nn/a. Lessons go straight into PRs here.\n'; } >"$T/gamma/$prof"
push gamma "a note, not candidates"
t  "a section holding only a note is removed with it" 0 "Kit candidates: the profile.s section held only a note \\('n/a\\. Lessons go straight into PRs here\\.'\\); removed with it" "$clean"
t  "…no candidates file is made for the note"       0 '^no file$'          gno_file
t  "…leaving exactly the template"                  0 '^same$'             same_as_template
# A section with a line the parser didn't read (here the heading ends in a form feed,
# which the profile's own reader takes for the heading and the parser doesn't): nothing
# is deleted that wasn't moved.
{ cat "$template"; printf '\n## Kit candidates\f\n\n- KC-1 [open] 2026-11-01 (new): unseen by the parser.\n'; } >"$T/gamma/$prof"
push gamma "a heading the parser misses"
printf 'KC-9\tdeferred\tnowhere\t\n' >"$gdec"
t  "a section with lines the parser didn't read is left where it is, exit 1" 1 "the profile.s Kit candidates section has 1 line\\(s\\) the parser didn.t read; the section is left where it is" "$clean"
gpatch_there() { "$clean" >/dev/null 2>&1; [ -e "$gpatch" ] && echo "a patch" || echo "no patch"; }
t  "…and no patch deletes it"                       0 '^no patch$'         gpatch_there
rm -f "$gdec"
# CRLF line endings: every line would come out changed, so the run refuses.
{ cat "$template"; printf '\n## Kit candidates\n\n- KC-1 [open] 2026-11-01 (new): saved with CRLF.\n'; } | sed "s/\$/$(printf '\r')/" >"$T/gamma/$prof"
push gamma "CRLF"
t  "a profile with CRLF line endings is refused, exit 1" 1 'the profile or the candidates file has CRLF line endings' "$clean"
t  "…with no patch"                                 0 '^no patch$'         gpatch_there
# A repo that has moved, with no decisions, whose file's comment is out of date: the
# patch sync-installs.sh points to is written.
cp "$template" "$T/gamma/$prof"
printf '# Kit candidates\n\n<!--\nAn earlier wording.\n-->\n\n- KC-1 [open] 2026-11-01 (new): moved long ago.\n' >"$T/gamma/$file"
push gamma "a moved repo with an old comment"
t  "no decisions, no section, an out-of-date comment: still a patch" 0 'kit-candidates\.md: replaced the format comment with the template.s' "$clean"
t  "…which brings the template's comment"           0 'Never delete a line' gapplied
git -C "$T/gamma" rm -q "$file"
# A section that isn't the last one: only it goes, and what follows stays.
{ awk '/^## Dependencies/ { print "## Kit candidates"; print ""; print "- KC-1 [open] 2026-11-01 (new): in the middle."; print "" } { print }' "$template"; } >"$T/gamma/$prof"
push gamma "a section in the middle"
"$clean" >/dev/null 2>&1
t  "a section in the middle: the section after it stays" 0 '^## Dependencies$' gprofile
t  "…the profile is the template again"             0 '^same$'             same_as_template
t  "…and its line is in the new file"               0 '^- KC-1 \[open\] 2026-11-01 \(new\): in the middle\.$' gapplied

# --- a decisions file after its patch is applied -----------------------------------------------------
# delta has moved, and its covered lines have shrunk to their summaries: two of one date
# and one PR, which no words tell apart any more.
new_repo delta
cp "$template" "$T/delta/$prof"
{
	grep -v '^none yet$' "$KIT/plugins/kit-dev/skills/project-profile/kit-candidates-template.md"
	cat <<'EOF'
- KC-1 [covered kit#9] 2026-11-01 (kit-dev:run-locally): First summary.
- KC-2 [covered kit#9] 2026-11-01 (kit-dev:run-locally): Second summary.
- KC-3 [deferred] 2026-11-01 (new): a kept lesson. Evidence: PR #1.
- KC-4 [open] 2026-11-02 (new): still open. Evidence: PR #2.
EOF
} >"$T/delta/$file"
push delta "moved, and a report applied"
printf '%s\n' "$T/delta" >"$HARVEST_SOURCES"
ddec=$HARVEST_STATE_DIR/$(state_id "$T/delta").decisions
ddecide() { printf '%s\n' "# decisions" "$@" | tr '|' '\t' >"$ddec"; }
ddecide "2026-11-01|covered kit#9|the port was taken|" "2026-11-01|covered kit#9|a stale build|" "2026-11-01|deferred|a kept lesson|"
t  "applied decisions whose words are gone: found by count, exit 0" 0 "decision line 2 \\(2026-11-01 'the port was taken'\\): already applied \\(one of 2 \\[covered kit#9\\] line\\(s\\) with that date or ID\\)" "$clean"
t  "…each of them"                                  0 "decision line 3 \\(2026-11-01 'a stale build'\\): already applied \\(one of 2 " "$clean"
t  "…the file is called spent, with the command that removes it" 0 "every decision in this file is already applied: it is spent\\. Delete it: rm $ddec\$" "$clean"
t  "…and nothing changes"                           0 'nothing to change'  "$clean"
still_there() { "$clean" >/dev/null; [ -f "$ddec" ] && echo "still there"; }
t  "…the script itself doesn't delete it"           0 '^still there$'      still_there
ddecide "2026-11-01|covered kit#9|the port was taken|" "2026-11-01|covered kit#9|a stale build|" "2026-11-01|covered kit#9|a third lesson|" "2026-11-01|deferred|a kept lesson|"
t  "one more decision than there are such lines: reported, exit 1" 1 "decision line 4 \\(2026-11-01 'a third lesson'\\): no such line on the base branch" "$clean"
tn "…and the file isn't called spent, though one decision in it is applied" 1 'is spent' "$clean"
# A line one decision still finds by its words isn't counted again for another.
ddecide "2026-11-01|covered kit#9|First summary|" "2026-11-01|covered kit#9|the port was taken|" "2026-11-01|covered kit#9|a stale build|"
t  "a line a decision found by its words isn't counted twice" 1 "decision line 4 \\(2026-11-01 'a stale build'\\): no such line on the base branch" "$clean"
t  "…while that decision is still found"            1 "decision line 2 \\(2026-11-01 'First summary'\\): already applied \\(KC-1 " "$clean"
# One line can't be two decisions' proof.
ddecide "2026-11-01|deferred|a kept lesson|" "2026-11-01|deferred|a lesson that changed before the patch|"
t  "two decisions and one such line: the second isn't called applied" 1 "decision line 3 \\(2026-11-01 'a lesson that changed before the patch'\\): no such line on the base branch" "$clean"
tn "…and the file isn't called spent"               1 'is spent'           "$clean"
# Decisions keyed by ID still find their lines after the patch: applied, not applied again.
ddecide "KC-1|covered kit#9||A summary the line no longer needs." "KC-3|deferred|a kept lesson|"
t  "a decision keyed by ID whose line has that status is already applied" 0 "decision line 2 \\(KC-1\\): already applied \\(KC-1 \\[covered kit#9\\]\\)" "$clean"
t  "…the line isn't rewritten"                      0 'nothing to change'  "$clean"
t  "…and a file of such decisions is spent"         0 'every decision in this file is already applied: it is spent' "$clean"
ddecide "KC-1|covered kit#9||" "2026-11-01|covered kit#9|the port was taken|" "2026-11-01|covered kit#9|a stale build|"
t  "a line a decision found by its ID isn't counted for another" 1 "decision line 4 \\(2026-11-01 'a stale build'\\): no such line on the base branch" "$clean"
# A covered line an earlier patch renumbered (its ID had been used twice): the decision
# has the old ID, and the line has only the summary it shrank to.
ddecide "KC-9|covered kit#9|the port was taken|First summary." "KC-3|deferred|a kept lesson|"
t  "a renumbered covered line is found by its summary" 0 "decision line 2 \\(KC-9 'the port was taken'\\): already applied \\(KC-1 \\[covered kit#9\\], by its summary\\)" "$clean"
t  "…so the file is spent"                           0 'it is spent'        "$clean"
ddecide "KC-9|covered kit#9|the port was taken|First summary." "KC-8|covered kit#9|a stale build|First summary."
t  "…one line is one decision's proof, by summary too" 1 "decision line 3 \\(KC-8 'a stale build'\\): no such line on the base branch" "$clean"
# Two lines shared KC-1 and the patch renumbered one to KC-2: both decisions are keyed
# KC-1, and the summary says which line is whose, in either order.
ddecide "KC-1|covered kit#9||Second summary." "KC-1|covered kit#9||First summary."
t  "two decisions with one old ID: each finds its own line by summary" 0 "decision line 2 \\(KC-1\\): already applied \\(KC-2 \\[covered kit#9\\], by its summary\\)" "$clean"
t  "…the other keeps the ID, and nothing is said of a summary" 0 "decision line 3 \\(KC-1\\): already applied \\(KC-1 \\[covered kit#9\\]\\)\$" "$clean"
t  "…and the file is spent, whatever order they came in" 0 'it is spent'     "$clean"
ddecide "KC-9|covered kit#9|the port was taken|A summary no line has."
t  "…and a summary no line has proves nothing"       1 "decision line 2 \\(KC-9 'the port was taken'\\): no such line on the base branch" "$clean"
ddecide "2026-11-01|covered kit#9|the port was taken|" "KC-4|declined|still open|"
t  "a file with a decision still to apply isn't spent" 0 'KC-4 → KC-4 \[declined\]' "$clean"
tn "…and isn't said to be"                          0 'is spent'           "$clean"
rm -f "$ddec"
printf '%s\n' "$T/alpha" >"$HARVEST_SOURCES"

# --- setup ----------------------------------------------------------------------------------------
rm -f "$decisions"
t  "no decisions files, nothing to move: says to run a harvest first" 0 'No decisions files in' "$clean"
printf '%s\n' "$T/not-a-repo" >"$T/sources2"; mkdir -p "$T/not-a-repo"
printf 'KC-1\tdeferred\t\t\n' >"$HARVEST_STATE_DIR/$(state_id "$T/not-a-repo").decisions"
not_repo() { HARVEST_SOURCES=$T/sources2 "$clean"; }
t  "a source that isn't a git repo"                 1 'not a git repo'     not_repo
rm -f "$HARVEST_STATE_DIR/$(state_id "$T/not-a-repo").decisions"
t  "…is nothing to report when it has no decisions" 0 'No decisions files in' not_repo
t  "--pr needs a number"                            2 'usage'              "$clean" --pr x
t  "an unknown argument"                            2 'usage'              "$clean" --nope
# A kit with no candidates template can't build a file: the run stops before it starts.
mkdir -p "$T/kc/scripts/lib" "$T/kc/plugins/kit-dev/skills/project-profile"
cp "$clean" "$KIT/scripts/kit-candidates.sh" "$T/kc/scripts/"; cp "$KIT/scripts/lib/repo.sh" "$T/kc/scripts/lib/"
cp "$template" "$T/kc/plugins/kit-dev/skills/project-profile/"
t  "no candidates template in the kit, exit 2"      2 'harvest-cleanup: no .*/kit-candidates-template\.md' "$T/kc/scripts/harvest-cleanup.sh"

done_testing
