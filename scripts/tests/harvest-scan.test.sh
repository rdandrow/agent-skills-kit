#!/usr/bin/env bash
# Cases for scripts/harvest-scan.sh and scripts/kit-candidates.sh, against throwaway
# source repos with throwaway remotes. The sources, state, and ideas files are moved
# into the scratch directory (HARVEST_SOURCES, HARVEST_STATE_DIR, HARVEST_IDEAS), so
# the kit's real ones are never read or written.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
scan=$KIT/scripts/harvest-scan.sh
cand=$KIT/scripts/kit-candidates.sh

export HARVEST_SOURCES=$T/sources HARVEST_STATE_DIR=$T/state HARVEST_IDEAS=$T/ideas
g() { git -C "$1" "${@:2}"; }

# new_source <name>: a repo with a remote and a profile with no candidates yet.
new_source() {
	git init -q --bare "$T/$1.git"
	git init -q -b main "$T/$1"
	g "$T/$1" remote add origin "$T/$1.git"
	mkdir -p "$T/$1/.claude"
	printf '# Project profile\n\n## Stack\n\nA thing.\n\n## Kit candidates\n\n<!--\nThe format comment.\n  - KC-<n> [<status>] YYYY-MM-DD (<target>): <lesson>\n-->\n\nnone yet\n' >"$T/$1/.claude/project-profile.md"
	g "$T/$1" add -A && g "$T/$1" commit -qm "start" && g "$T/$1" push -q origin main 2>/dev/null
	git -C "$T/$1.git" symbolic-ref HEAD refs/heads/main
	g "$T/$1" remote set-head origin main
}
# candidates <repo> <line>...: replace the profile's Kit candidates lines, then commit.
candidates() {
	local repo=$T/$1; shift
	sed '/^none yet$/d; /^- /d' "$repo/.claude/project-profile.md" >"$T/p.tmp"
	{ cat "$T/p.tmp"; printf '%s\n' "$@"; } >"$repo/.claude/project-profile.md"
	g "$repo" add -A && g "$repo" commit -qm "candidates" && g "$repo" push -q origin main 2>/dev/null
}
new_source alpha
new_source beta
printf '%s\n' "$T/alpha" "$T/beta" >"$HARVEST_SOURCES"

# --- kit-candidates.sh parse -------------------------------------------------------------
cat >"$T/profile.md" <<'EOF'
# Project profile

## Kit candidates

<!--
Format:
  - KC-<n> [<status>] YYYY-MM-DD (<target>): <lesson>
- 2026-01-01 (x): a line inside the comment is never a candidate
-->

- KC-3 [open] 2026-12-01 (kit-dev:run-locally): a forked child keeps the port. Evidence: PR #8.
- KC-4 [covered kit#30] 2026-12-01 (kit-ci:lighthouse-ci): autodiscovery stops at 5 pages.
- KC-5 [deferred] 2026-12-02 (new): an authorization matrix skill. Evidence: PR #9.
- 2026-11-20 (kit-testing:playwright-e2e): an older line
  that wraps onto a second line. Evidence: PR #3.

  And has a second paragraph, after a blank line.

not indented, after a blank line: a line of its own
- KC-6 [maybe] 2026-12-02 (new): an unknown status.
- just a sentence with no date
none yet

## Next heading

- 2026-01-02 (x): a line under another heading is never a candidate
EOF
parse() { "$cand" parse <"$T/profile.md"; }
t  "an open line: ID, status, date, target, lesson"  0 $'^KC\tKC-3\topen\t2026-12-01\tkit-dev:run-locally\ta forked child' parse
t  "a covered line keeps its PR number"             0 $'^KC\tKC-4\tcovered kit#30\t'  parse
t  "an older-format line has no ID"                 0 $'^OLD\t-\t-\t2026-11-20\tkit-testing:playwright-e2e\tan older line' parse
t  "an indented line continues the one above"       0 'an older line that wraps onto a second line\. Evidence: PR #3\.' parse
t  "…and so does an indented paragraph after a blank line" 0 $'^OLD\t.*wraps onto a second line\\. Evidence: PR #3\\. And has a second paragraph, after a blank line\\.$' parse
t  "…but an unindented line after a blank line is its own, malformed" 0 $'^BAD\t-\t-\t-\t-\tnot indented, after a blank line' parse
t  "an unknown status is malformed"                 0 $'^BAD\t.*KC-6 \\[maybe\\]'          parse
t  "a line in neither format is malformed"          0 $'^BAD\t.*just a sentence'           parse
tn "lines inside the format comment are skipped"    0 'inside the comment'                parse
tn "lines under another heading are skipped"        0 'another heading'                   parse
tn "'none yet' is skipped"                          0 'none yet'                          parse
count() { "$cand" parse <"$T/profile.md" | wc -l | tr -d ' '; }
t  "seven lines, no more"                           0 '^7$'                               count
edge() { printf '## Kit candidates\n\n<!--\n## not a heading\n-->\n- KC-1 [open] 2026-12-01 (kit-dev:x (sub)): lesson one.\n  - KC-2 [open] 2026-12-01 (y): indented.\n* 2026-11-01 (z): star bullet.\n' | "$cand" parse; }
t  "a '## ' line inside the comment doesn't end the section" 0 $'^KC\tKC-1\t'           edge
t  "a target may hold parentheses"                  0 $'^KC\tKC-1\topen\t2026-12-01\tkit-dev:x \\(sub\\)\tlesson one\\.$' edge
t  "an indented bullet is its own entry"            0 $'^KC\tKC-2\topen\t2026-12-01\ty\tindented\\.$' edge
t  "a '*' bullet is read too"                       0 $'^OLD\t-\t-\t2026-11-01\tz\tstar bullet\\.$' edge
# A candidate for a skill the kit doesn't have names it in the target.
newt() { printf '%s\n' '# Kit candidates' '' '- KC-1 [open] 2026-12-06 (new: kit-testing:authz-matrix): a matrix of role by procedure. Local skill: .claude/skills/authz-matrix/. Evidence: PR #4.' '- 2026-12-05 (new: kit-dev:debug-routine): an older-format line: with a colon in its lesson.' '- KC-2 [open] 2026-12-06 (new, kit-dev or kit-testing): a loosely named target.' | "$cand" parse --file; }
t  "a 'new: <plugin>:<name>' target is read whole"  0 $'^KC\tKC-1\topen\t2026-12-06\tnew: kit-testing:authz-matrix\ta matrix of role by procedure\\. Local skill: \\.claude/skills/authz-matrix/\\. Evidence: PR #4\\.$' newt
t  "…in an older-format line too, colons in the lesson and all" 0 $'^OLD\t-\t-\t2026-12-05\tnew: kit-dev:debug-routine\tan older-format line: with a colon in its lesson\\.$' newt
t  "…and a loosely named target isn't malformed"    0 $'^KC\tKC-2\topen\t2026-12-06\tnew, kit-dev or kit-testing\ta loosely named target\\.$' newt
tn "…none of the three is"                          0 $'^BAD'                             newt
t  "no section: no rows"                            0 '^$'                                sh -c "printf '## Stack\n\nx\n' | '$cand' parse"
# --file: the whole input is candidates (.claude/kit-candidates.md).
cat >"$T/candidates.md" <<'EOF'
# Kit candidates

<!--
  - KC-<n> [<status>] YYYY-MM-DD (<target>): <lesson>
- KC-9 [open] 2026-01-01 (x): a line inside the comment is never a candidate
-->

- KC-1 [open] 2026-12-01 (kit-dev:wrap-up): the first line of the file. Evidence: PR #1.
- 2026-11-20 (new): an older line
  that wraps.
## A heading someone added
- KC-2 [deferred] 2026-12-02 (new): after the heading.
EOF
fparse() { "$cand" parse --file <"$T/candidates.md"; }
flines() { "$cand" parse --file --lines <"$T/candidates.md"; }
t  "--file: a line with no section heading above it is read" 0 $'^KC\tKC-1\topen\t2026-12-01\tkit-dev:wrap-up\tthe first line of the file' fparse
t  "…and so is the one after a heading"             0 $'^KC\tKC-2\tdeferred\t'          fparse
t  "…a wrapped older line too"                      0 $'^OLD\t-\t-\t2026-11-20\tnew\tan older line that wraps\\.$' fparse
t  "…a heading in the file is malformed, not skipped" 0 $'^BAD\t-\t-\t-\t-\t## A heading someone added$' fparse
tn "…the title isn't a row"                         0 '# Kit candidates'                  fparse
tn "…nor a line inside the comment"                 0 'KC-9'                              fparse
fcount() { fparse | wc -l | tr -d ' '; }
t  "…four rows, no more"                            0 '^4$'                               fcount
t  "--file --lines: each row's line numbers in the file" 0 $'^OLD\t.*\t9\t10$'           flines
t  "…in either order"                               0 $'^KC\tKC-1\t.*\t8\t8$'            "$cand" parse --lines --file <"$T/candidates.md"
two_titles() { printf '# Kit candidates\n\n- KC-1 [open] 2026-12-01 (a): one.\n# Notes for later\n- KC-2 [open] 2026-12-02 (b): two.\n' | "$cand" parse --file; }
t  "--file: only the first '# ' line is the title; a later one is malformed" 0 $'^BAD\t-\t-\t-\t-\t# Notes for later$' two_titles
t  "…and the lines around it are still read"        0 $'^KC\tKC-2\topen\t'              two_titles
crlf() { printf '## Kit candidates\r\n\r\n- KC-1 [open] 2026-12-01 (a): saved with CRLF.\r\n' | "$cand" parse; }
t  "CRLF line endings: the section is still found"  0 $'^KC\tKC-1\topen\t2026-12-01\ta\tsaved with CRLF\\.$' crlf
tn "without --file, a candidates file has no section to read" 0 'KC-1'                   "$cand" parse <"$T/candidates.md"
tn "with --file, a profile's other sections aren't skipped silently" 0 '^$'              "$cand" parse --file <"$T/profile.md"

# --- kit-candidates.sh diff ------------------------------------------------------------------
"$cand" parse <"$T/profile.md" >"$T/old.tsv"
sed -e 's/a forked child keeps the port/a forked child keeps the port, and its children too/' \
	-e 's/^- KC-4 .*/- KC-4 [covered kit#30] 2026-12-01 (kit-ci:lighthouse-ci): stops at 5./' \
	-e 's/^- KC-5 \[deferred\]/- KC-5 [declined]/' \
	"$T/profile.md" >"$T/new.md"
# Three more lines, in the section (before its "none yet").
awk '/^none yet$/ {
	print "- KC-7 [open] 2026-12-03 (new): a brand new lesson. Evidence: PR #10."
	print "- KC-7 [open] 2026-12-03 (new): the same ID from another branch."
	print "- 2026-12-03 (new): a new older-format line."
} { print }' "$T/new.md" >"$T/new2.md" && mv "$T/new2.md" "$T/new.md"
"$cand" parse <"$T/new.md" >"$T/new.tsv"
d() { "$cand" diff "$T/old.tsv" "$T/new.tsv"; }
t  "an open line whose lesson changed is CHANGED"   0 $'^CHANGED\tKC-3\topen'             d
t  "a new ID is NEW"                                0 $'^NEW\tKC-7\topen\t2026-12-03'     d
t  "a new older-format line is NEW"                 0 $'^NEW\t-\t-\t2026-12-03\tnew\ta new older-format line' d
t  "two lines with one ID: DUP"                     0 $'^DUP\tKC-7\t.*2 lines use this ID' d
t  "malformed lines are always listed"              0 $'^BAD\t.*KC-6 \\[maybe\\]'          d
tn "a covered line that got shorter isn't reported"  0 'KC-4'                              d
tn "a decided line whose status changed isn't reported" 0 'KC-5'                          d
tn "an unchanged older-format line isn't reported"  0 'an older line'                     d
reopened() { sed 's/^- KC-4 .*/- KC-4 [open] 2026-12-01 (kit-ci:lighthouse-ci): it came back./' "$T/profile.md" | "$cand" parse >"$T/re.tsv"; "$cand" diff "$T/old.tsv" "$T/re.tsv"; }
t  "a decided line back to open is CHANGED"         0 $'^CHANGED\tKC-4\topen'             reopened
# A decided line that just got its ID in place of an older line isn't new.
applied() {
	printf '%s\n' '## Kit candidates' '' '- 2026-11-20 (x): an old covered lesson. Evidence: PR #1.' '- 2026-11-21 (y): an old open lesson.' | "$cand" parse >"$T/a-old.tsv"
	printf '%s\n' '## Kit candidates' '' '- KC-1 [covered kit#30] 2026-11-20 (x): an old covered lesson.' '- KC-2 [open] 2026-11-21 (y): an old open lesson.' | "$cand" parse >"$T/a-new.tsv"
	"$cand" diff "$T/a-old.tsv" "$T/a-new.tsv"
}
tn "a decided line that just got its ID isn't NEW"  0 'KC-1'                              applied
tn "an open line that only got its ID isn't NEW (a cleanup applied)" 0 'KC-2'          applied
reworded() {
	printf '%s\n' '## Kit candidates' '' '- 2026-11-21 (y): an old open lesson.' | "$cand" parse >"$T/w-old.tsv"
	printf '%s\n' '## Kit candidates' '' '- KC-2 [open] 2026-11-21 (y): an old open lesson, with more evidence.' | "$cand" parse >"$T/w-new.tsv"
	"$cand" diff "$T/w-old.tsv" "$T/w-new.tsv"
}
t  "…but one whose text changed too is NEW"         0 $'^NEW\tKC-2\topen'             reworded
renumbered() {
	printf '%s\n' '## Kit candidates' '' '- KC-3 [open] 2026-11-21 (a): first.' '- KC-3 [open] 2026-11-25 (b): second.' | "$cand" parse >"$T/n-old.tsv"
	printf '%s\n' '## Kit candidates' '' '- KC-3 [open] 2026-11-21 (a): first.' '- KC-4 [open] 2026-11-25 (b): second.' | "$cand" parse >"$T/n-new.tsv"
	"$cand" diff "$T/n-old.tsv" "$T/n-new.tsv"
}
tn "a renumbered duplicate isn't NEW"               0 'KC-4'                              renumbered
renumbered_covered() {
	printf '%s\n' '## Kit candidates' '' '- KC-1 [open] 2026-12-04 (kit-dev:work-step): read the installed source first. Evidence: PR #1.' '- KC-1 [covered kit#30] 2026-12-01 (kit-ci:watch-pr-ci): an earlier line.' | "$cand" parse >"$T/rc-old.tsv"
	printf '%s\n' '## Kit candidates' '' '- KC-10 [covered kit#38] 2026-12-04 (kit-dev:work-step): read the installed source.' '- KC-1 [covered kit#30] 2026-12-01 (kit-ci:watch-pr-ci): an earlier line.' | "$cand" parse >"$T/rc-new.tsv"
	"$cand" diff "$T/rc-old.tsv" "$T/rc-new.tsv"
}
tn "a duplicate renumbered, covered, and shortened in one patch isn't NEW" 0 'KC-10'      renumbered_covered
second_decided() {
	printf '%s\n' '## Kit candidates' '' '- KC-1 [open] 2026-12-04 (kit-dev:work-step): the first lesson.' | "$cand" parse >"$T/sd-old.tsv"
	printf '%s\n' '## Kit candidates' '' '- KC-1 [open] 2026-12-04 (kit-dev:work-step): the first lesson.' '- KC-2 [deferred] 2026-12-04 (kit-dev:work-step): a different lesson, same day and target.' | "$cand" parse >"$T/sd-new.tsv"
	"$cand" diff "$T/sd-old.tsv" "$T/sd-new.tsv"
}
t  "…but a decided line beside one that kept its ID is" 0 '^NEW.KC-2.deferred'            second_decided
evidence() {
	printf '%s\n' '## Kit candidates' '' '- KC-5 [deferred] 2026-11-20 (new): a skill. Evidence: PR #1.' | "$cand" parse >"$T/e-old.tsv"
	printf '%s\n' '## Kit candidates' '' '- KC-5 [deferred] 2026-11-20 (new): a skill. Evidence: PR #1, and PR #7 hit it too.' | "$cand" parse >"$T/e-new.tsv"
	"$cand" diff "$T/e-old.tsv" "$T/e-new.tsv"
}
t  "a deferred line with new evidence is CHANGED"   0 $'^CHANGED\tKC-5\tdeferred'          evidence
dup_old() {
	printf '%s\n' '## Kit candidates' '' '- KC-7 [open] 2026-12-01 (a): first.' '- KC-7 [open] 2026-12-01 (b): second.' | "$cand" parse >"$T/d.tsv"
	"$cand" diff "$T/d.tsv" "$T/d.tsv"
}
deferral() {
	printf '%s\n' '## Kit candidates' '' '- KC-3 [open] 2026-12-01 (new): a lesson. Evidence: PR #1.' | "$cand" parse >"$T/f-old.tsv"
	printf '%s\n' '## Kit candidates' '' '- KC-3 [deferred] 2026-12-01 (new): a lesson. Evidence: PR #1.' | "$cand" parse >"$T/f-new.tsv"
	"$cand" diff "$T/f-old.tsv" "$T/f-new.tsv"
}
tn "an open line moved to deferred isn't CHANGED"   0 'KC-3'                              deferral
reused() {
	printf '%s\n' '## Kit candidates' '' '- KC-3 [covered kit#5] 2026-12-01 (a): first.' | "$cand" parse >"$T/r-old.tsv"
	printf '%s\n' '## Kit candidates' '' '- KC-3 [open] 2026-12-09 (b): a different lesson, same number.' | "$cand" parse >"$T/r-new.tsv"
	"$cand" diff "$T/r-old.tsv" "$T/r-new.tsv"
}
retargeted() {
	printf '%s\n' '## Kit candidates' '' '- KC-7 [open] 2026-12-01 (new): a debugging routine. Evidence: PR #4.' '- KC-8 [covered kit#5] 2026-12-01 (new): a covered one.' | "$cand" parse >"$T/t-old.tsv"
	printf '%s\n' '## Kit candidates' '' '- KC-7 [open] 2026-12-01 (new: kit-dev:debug-routine): a debugging routine. Evidence: PR #4.' '- KC-8 [covered kit#5] 2026-12-01 (kit-dev:work-step): a covered one.' | "$cand" parse >"$T/t-new.tsv"
	"$cand" diff "$T/t-old.tsv" "$T/t-new.tsv"
}
t  "an open line whose target alone changed is CHANGED" 0 $'^CHANGED\tKC-7\topen\t2026-12-01\tnew: kit-dev:debug-routine\t' retargeted
tn "…not a reused ID"                                0 'DUP'                              retargeted
tn "…and a decided line that was retargeted isn't reported" 0 'KC-8'                     retargeted
t  "an ID reused by a different line is DUP"        0 $'^DUP\tKC-3\topen\t2026-12-09\tb\treuses an ID' reused
tn "an unchanged duplicate isn't CHANGED"           0 'CHANGED'                           dup_old
t  "…but is still a DUP"                            0 $'^DUP\tKC-7'                        dup_old
t  "diff of nothing against a profile: all NEW"     0 $'^NEW\tKC-3'                       sh -c ": >'$T/empty.tsv'; '$cand' diff '$T/empty.tsv' '$T/old.tsv'"
t  "diff with a missing file"                       2 "can't read"                        "$cand" diff "$T/old.tsv" "$T/nope.tsv"
t  "no mode"                                        2 'usage'                             "$cand"
t  "parse takes only --file and --lines"            2 'usage'                             "$cand" parse extra
t  "…in any position"                               2 'usage'                             "$cand" parse --file extra

# --- harvest-scan.sh: files and candidates ------------------------------------------------------
run() { (cd "$KIT" && "$scan" "$@"); }
t  "a first scan lists the changed profile"         0 '\.claude/project-profile\.md'      run
t  "…with no baseline: diff from none"              0 'diff from: none \(new since baseline\)' run
t  "…and saves the branch tips as pending"          0 'saved this scan.s branch tips as pending' run
state_files() { ls "$HARVEST_STATE_DIR"; }
t  "…in the state dir it was given, not the kit's"  0 'alpha\.pending'                    state_files
t  "--mark-harvested promotes them"                 0 'alpha: marked harvested \([0-9]+ branch tips\)' run --mark-harvested
nothing() { run | grep -A3 "alpha (since" | grep -c 'no committed changes'; }
t  "nothing new since the last harvest: no committed changes" 0 '^1$'                     nothing

candidates alpha '- KC-1 [open] 2026-12-02 (kit-dev:run-locally): a forked child keeps the port. Evidence: PR #1.' \
	'- 2026-11-30 (new): an authorization matrix skill. Evidence: PR #2.'
t  "new candidate lines are listed under the profile" 0 'Kit candidates to read \(2\):'   run
t  "…an ID'd line with its status"                  0 'NEW +KC-1 \[open\] 2026-12-02 \(kit-dev:run-locally\): a forked child' run
t  "…an older-format line as (no ID)"               0 'NEW +\(no ID\) 2026-11-30 \(new\): an authorization matrix' run
run --mark-harvested >/dev/null
candidates alpha '- KC-1 [covered kit#40] 2026-12-02 (kit-dev:run-locally): a forked child keeps the port.' \
	'- 2026-11-30 (new): an authorization matrix skill. Evidence: PR #2.' \
	'- KC-2 [open] 2026-12-03 (kit-ci:watch-pr-ci): note the run id.' \
	'- an undated line'
t  "after a harvest: only the new line, and the malformed one" 0 'Kit candidates to read \(2\):' run
t  "…the new one"                                   0 'NEW +KC-2 \[open\]'                run
t  "…the malformed one"                             0 'MALFORMED +- an undated line'      run
tn "…not the covered line that shrank"              0 'KC-1'                              run
tn "…not the unchanged older line"                  0 'NEW +\(no ID\)'                    run

# --- harvest-scan.sh: deferred ideas ------------------------------------------------------------
cat >"$HARVEST_IDEAS" <<'EOF'
# a comment
[authz-matrix]
change: a skill for authorization matrices
bar: 2
repos: alpha
match: authori[sz]ation (test )?matrix
# a note inside a block

[nothing-yet]
change: something no repo shows
bar: 2
repos:
match: zebra crossing
EOF
t  "an idea short of its bar isn't listed as met"   0 '0 of 2 ideas meet their bar'       run
tn "…by name"                                       0 'authz-matrix\] meets'              run
candidates beta '- KC-1 [open] 2026-12-04 (new): an Authorisation Matrix for every procedure. Evidence: PR #5.'
t  "a matching line in a second repo meets the bar" 0 '\[authz-matrix\] meets its bar: 2 of 2 repos: alpha beta\(new\)' run
t  "…with the change it would make"                 0 'a skill for authorizat?ion matrices' run
t  "…and the count"                                 0 '1 of 2 ideas meet their bar'       run
recorded() { run >/dev/null; cat "$HARVEST_STATE_DIR/ideas.status"; }
t  "the ideas that met their bar are recorded for kit-status.sh" 0 '^met authz-matrix$' recorded
t  "…with the scan's date"                          0 '^scanned [0-9]{4}-[0-9]{2}-[0-9]{2}$' recorded
candidates beta '- KC-1 [declined] 2026-12-04 (new): an authorization matrix.'
t  "a declined line isn't evidence"                 0 '0 of 2 ideas meet their bar'       run
candidates beta '- KC-1 [deferred] 2026-12-04 (new): an authorization matrix.'
t  "a deferred line is evidence"                    0 '1 of 2 ideas meet their bar'       run
printf '[broken]\nchange: no bar or match\n' >>"$HARVEST_IDEAS"
t  "an idea with neither a review date nor a bar is flagged" 0 "\\[broken\\] has neither review-by: nor bar:" run
printf '[wordy]\nchange: x\nbar: two\nmatch: x\n' >>"$HARVEST_IDEAS"
t  "a bar that isn't a number is flagged, not met"  0 "\\[wordy\\] bar: must be a whole number, not 'two'" run
tn "…and never counted as met"                      0 '\[wordy\] meets'                   run
printf '[badre]\nchange: x\nbar: 1\nmatch: (unclosed\n\n[after-bad]\nchange: still checked\nbar: 1\nrepos: alpha\nmatch: zzqq\n' >>"$HARVEST_IDEAS"
t  "an invalid pattern is flagged"                  0 "\\[badre\\] match: isn't a valid extended regex" run
t  "…and the ideas after it are still checked"      0 '\[after-bad\] meets its bar: 1 of 1'   run
t  "…and the scan still finishes"                   0 'saved this scan.s branch tips as pending' run
printf '[shouty]\nchange: x\nbar: 2\nrepos: alpha\nmatch: AUTHORI[SZ]ATION MATRIX\n' >>"$HARVEST_IDEAS"
printf '[by-folder-name]\nchange: x\nbar: 1\nrepos:\nmatch: ^alpha$|alpha\n' >>"$HARVEST_IDEAS"
t  "a pattern matches candidate text, not folder names" 0 '\[shouty\] meets'             run
tn "…so a folder name alone is no evidence"         0 '\[by-folder-name\] meets'        run
printf '[commas]\nchange: x\nbar: 3\nrepos: alpha, beta\nmatch: authori[sz]ation matrix\n' >>"$HARVEST_IDEAS"
tn "repos: may be comma-separated, each counted once" 0 '\[commas\] meets'              run
printf '[glob]\nchange: x\nbar: 2\nrepos: *\nmatch: zzqq\n' >>"$HARVEST_IDEAS"
tn "a * in repos: isn't expanded to file names"     0 '\[glob\] meets'                  run
t  "patterns ignore case"                           0 '\[shouty\] meets its bar: 2 of 2'      run
printf 'stray text\n' >>"$HARVEST_IDEAS"
t  "an unreadable line is flagged, not skipped"     0 'unreadable line: stray text'       run

# --- harvest-scan.sh: review dates, and ideas without a bar ---------------------------------------
# beta's profile still has the deferred authorization-matrix line from above.
cat >"$HARVEST_IDEAS" <<'EOF'
[dated]
change: decide the dated idea
waiting-on: a prototype in one repo
review-by: 2026-12-19

[both]
change: a date and a bar
bar: 2
repos: alpha
match: authori[sz]ation matrix
review-by: 2026-12-10

[evidence-only]
change: a pattern and no bar
review-by: 2027-01-01
repos: alpha
match: authori[sz]ation matrix
EOF
on() { local day=$1; shift; HARVEST_TODAY=$day run "$@"; }
tn "an idea before its review date isn't due"        0 '\[dated\] is due'                  on 2026-12-18
tn "…and its change isn't printed"                   0 'decide the dated idea'             on 2026-12-18
t  "an idea is due on its review date, with what it waits on" 0 '\[dated\] is due for review \(review-by 2026-12-19\): waiting on a prototype in one repo' on 2026-12-19
t  "…and after it"                                   0 '\[dated\] is due for review'       on 2026-12-20
t  "…with the change it would make"                  0 'decide the dated idea'             on 2026-12-20
t  "…and the count of ideas due"                     0 '2 of 3 ideas are due for review'   on 2026-12-20
tn "no idea due: no count line"                      0 'due for review'                    on 2026-12-01
tn "a review date alone is enough: nothing is flagged" 0 '⚠ \[dated\]'                     on 2026-12-01
t  "an idea with a date and a bar still meets its bar" 0 '\[both\] meets its bar: 2 of 2 repos: alpha beta\(new\)' on 2026-12-01
t  "a pattern without a bar reports the new evidence" 0 '\[evidence-only\] also shows in: beta \(not in its repos: line yet\)' on 2026-12-01
tn "…and is never counted as met"                    0 'evidence-only\] meets'             on 2026-12-01
t  "how many ideas have a bar is recorded for kit-status.sh" 0 '^bars 1$'           recorded
t  "…and the bar line counts only those"              0 '1 of 1 ideas meet their bar'      on 2026-12-01
# The scan's own date is the one date the file holds: without its line, no date at all
# (the case once named the fixture's review date, and failed on the day that date came).
recorded_ideas() { recorded | grep -v '^scanned '; }
tn "review dates aren't cached: kit-status.sh reads the file" 0 '[0-9]{4}-[0-9]{2}-[0-9]{2}' recorded_ideas
t  "the scan says when the date is overridden"       0 'compared with HARVEST_TODAY=2026-12-01' on 2026-12-01
tn "…and says nothing when it isn't"                 0 'HARVEST_TODAY'                     run
t  "a HARVEST_TODAY that isn't a date stops the scan" 2 "HARVEST_TODAY must be a date like 2026-12-19, not 'tomorrow'" on tomorrow
# A short note after " #" on repos:, bar:, or review-by: isn't part of the value.
cp "$HARVEST_IDEAS" "$T/ideas.keep"
printf '[noted]\nchange: an idea with notes on its lines\nrepos: alpha # a request in a session, 2026-12-01\nbar: 3 # three repos\nreview-by: 2026-12-10 # the user said yes\nmatch: zz#qq\n' >"$HARVEST_IDEAS"
tn "a note after # on repos: isn't counted as repos" 0 '\[noted\] meets'                  on 2026-12-01
t  "…nor part of the review date"                    0 '\[noted\] is due for review \(review-by 2026-12-10\)' on 2026-12-10
tn "…so the date isn't flagged"                      0 '\[noted\] review-by: must be'     on 2026-12-10
tn "…nor the bar"                                    0 '\[noted\] bar: must be'           on 2026-12-10
printf '[noted]\nchange: x\nrepos: alpha # one, two, three\nbar: 1 # one is enough\n' >"$HARVEST_IDEAS"
t  "…and the bar before the note still counts"       0 '\[noted\] meets its bar: 1 of 1 repos: alpha$' run
cp "$T/ideas.keep" "$HARVEST_IDEAS"
printf '\n[baddate]\nchange: x\nreview-by: 2026-13-01\n' >>"$HARVEST_IDEAS"
t  "a review date that isn't a date is flagged"      0 "\\[baddate\\] review-by: must be a date like 2026-12-19, not '2026-13-01'" run
printf '\n[baddate-bar]\nchange: x\nbar: 1\nrepos: alpha\nreview-by: 12/19/2026\n' >>"$HARVEST_IDEAS"
t  "a bad review date doesn't hide a bar that's met" 0 '\[baddate-bar\] meets its bar: 1 of 1 repos: alpha' run
t  "…and is still flagged"                           0 "\\[baddate-bar\\] review-by: must be a date" run
tn "…without a second flag for having neither"       0 'baddate-bar\] has neither'         run
printf '\n[badbar-due]\nchange: x\nbar: two\nreview-by: 2026-01-01\n' >>"$HARVEST_IDEAS"
t  "a bad bar doesn't hide a review that's due"      0 '\[badbar-due\] is due for review'  run
t  "…and is still flagged"                           0 "\\[badbar-due\\] bar: must be a whole number" run
printf '\n[nomatch]\nchange: x\nbar: 1\nrepos: alpha\n' >>"$HARVEST_IDEAS"
t  "a bar with no pattern counts the repos listed"   0 '\[nomatch\] meets its bar: 1 of 1 repos: alpha' run
printf '\n[badre-due]\nchange: x\nmatch: (unclosed\nreview-by: 2026-01-01\n' >>"$HARVEST_IDEAS"
t  "a bad pattern doesn't hide a review that's due"  0 '\[badre-due\] is due for review \(review-by 2026-01-01\)$' run
t  "…and is still flagged"                           0 "\\[badre-due\\] match: isn't a valid extended regex" run
t  "a bad HARVEST_TODAY doesn't stop --mark-harvested, which compares no dates" 0 'marked harvested' on tomorrow --mark-harvested
# A header the parser can't read ends the idea above it: its keys belong to neither.
printf '[kept]\nchange: the kept idea\nreview-by: 2027-06-01\n[oops] trailing words\nreview-by: 2020-01-01\nchange: the lost idea\n\n[spaced]   \nchange: a header with trailing spaces\nreview-by: 2020-02-02\r\n' >"$HARVEST_IDEAS"
t  "an unreadable header is flagged"                 0 'unreadable line: \[oops\] trailing words' run
tn "…and its keys don't land on the idea above"      0 '\[kept\] is due'                   run
tn "…nor its change"                                 0 'the lost idea'                     run
t  "trailing spaces and a CR aren't part of a line"  0 '\[spaced\] is due for review \(review-by 2020-02-02\)$' run
t  "no idea has a bar: the scan says so"             0 'no idea has a bar'                 run
rm -f "$HARVEST_IDEAS"
tn "no ideas file: no ideas section"                0 'deferred ideas'                    run

# --- review cases: branches, lineage, deletions, shared folder names -----------------------------
run --mark-harvested >/dev/null
# Two unmerged branches each add a line: both are listed, each with its branch.
g "$T/alpha" switch -q -c featA
candidates alpha '- KC-3 [open] 2026-12-05 (new): from branch A.' && g "$T/alpha" push -q origin featA 2>/dev/null
g "$T/alpha" switch -q main && g "$T/alpha" switch -q -c featB
candidates alpha '- KC-4 [open] 2026-12-05 (new): from branch B.' && g "$T/alpha" push -q origin featB 2>/dev/null
g "$T/alpha" switch -q main
t  "a line on one unmerged branch is listed"        0 'NEW +KC-3 \[open\] .*from branch A\. +\[only on: featA\]' run
t  "…and another branch's line too"                 0 'NEW +KC-4 \[open\] .*from branch B\. +\[only on: featB\]' run
t  "…each once, local and remote counted together"  0 'Kit candidates to read \(2\)'       run
# The same new ID on two branches is a clash.
g "$T/alpha" switch -q featA
candidates alpha '- KC-3 [open] 2026-12-05 (new): from branch A.' '- KC-8 [open] 2026-12-05 (new): A takes eight.' && g "$T/alpha" push -q origin featA 2>/dev/null
g "$T/alpha" switch -q featB
candidates alpha '- KC-4 [open] 2026-12-05 (new): from branch B.' '- KC-8 [open] 2026-12-05 (new): B takes eight too.' && g "$T/alpha" push -q origin featB 2>/dev/null
g "$T/alpha" switch -q main
t  "one new ID on two branches is a DUP-ID"         0 'DUP-ID +KC-8: used by different new lines on different branches' run
run --mark-harvested >/dev/null
# A line on origin/main that the local main doesn't have yet is on the default branch.
clone=$T/alpha-clone
git clone -q "$T/alpha.git" "$clone" && g "$clone" switch -q main
candidates alpha-clone '- KC-9 [open] 2026-12-05 (new): pushed from elsewhere.'
t  "a line only on origin/main is on the default branch" 0 'NEW +KC-9 \[open\] 2026-12-05 \(new\): pushed from elsewhere\.$' run
tn "…so it isn't marked as unmerged"                0 'KC-9.*only on'                     run
run --mark-harvested >/dev/null
g "$T/alpha" pull -q origin main 2>/dev/null
# A line harvested on a branch doesn't come back when the branch is squash-merged: one
# new commit on main holding main's lines plus featA's.
candidates alpha '- KC-1 [covered kit#40] 2026-12-02 (kit-dev:run-locally): a forked child keeps the port.' \
	'- 2026-11-30 (new): an authorization matrix skill. Evidence: PR #2.' \
	'- KC-2 [open] 2026-12-03 (kit-ci:watch-pr-ci): note the run id.' \
	'- an undated line' '- KC-3 [open] 2026-12-05 (new): from branch A.' '- KC-8 [open] 2026-12-05 (new): A takes eight.' '- KC-9 [open] 2026-12-05 (new): pushed from elsewhere.'
t  "a squash-merged branch's harvested lines aren't NEW again" 0 'no committed changes|Kit candidates to read \(1\)' run
tn "…none of them"                                  0 'NEW +KC-(3|8) '                    run
run --mark-harvested >/dev/null
# The last harvest saw featA, whose profile lacks main's older lines. A new line on main
# is compared with main's own last-harvested version, not featA's.
candidates alpha '- KC-1 [covered kit#40] 2026-12-02 (kit-dev:run-locally): a forked child keeps the port.' \
	'- 2026-11-30 (new): an authorization matrix skill. Evidence: PR #2.' \
	'- KC-2 [open] 2026-12-03 (kit-ci:watch-pr-ci): note the run id.' \
	'- an undated line' '- KC-5 [open] 2026-12-06 (new): new on main.'
t  "a branch is compared with its own lineage"      0 'Kit candidates to read \(2\):'      run
t  "…so only main's new line (and the malformed one)" 0 'NEW +KC-5 '                        run
tn "…not main's older lines"                        0 'NEW +KC-2|NEW +\(no ID\)'           run
run --mark-harvested >/dev/null
# A deleted profile on one source doesn't stop the scan of the next.
g "$T/alpha" rm -q .claude/project-profile.md && g "$T/alpha" commit -qm "drop the profile" && g "$T/alpha" push -q origin main 2>/dev/null
candidates beta '- KC-2 [open] 2026-12-07 (new): beta goes on.'
t  "a deleted profile doesn't stop the scan"        0 'NEW +KC-2 \[open\] .*beta goes on'   run
t  "…which still saves the tips"                    0 'saved this scan.s branch tips as pending' run
# Two sources with the same folder name count as two repos.
mkdir -p "$T/x" "$T/y"
for d in x y; do
	git init -q -b main "$T/$d/app"; mkdir -p "$T/$d/app/.claude"
	printf '## Kit candidates

- KC-1 [open] 2026-12-08 (new): a zebra crossing.
' >"$T/$d/app/.claude/project-profile.md"
	g "$T/$d/app" add -A && g "$T/$d/app" commit -qm start
	git init -q --bare "$T/$d/app.git"; g "$T/$d/app" remote add origin "$T/$d/app.git"
	g "$T/$d/app" push -q origin main 2>/dev/null; g "$T/$d/app" remote set-head origin main
done
printf '%s\n' "$T/x/app" "$T/y/app" >"$T/same-name"
printf '[zebra]\nchange: x\nbar: 2\nrepos:\nmatch: zebra crossing\n' >"$T/zebra-ideas"
same_name() { HARVEST_SOURCES=$T/same-name HARVEST_IDEAS=$T/zebra-ideas HARVEST_STATE_DIR=$T/state2 run; }
t  "two sources with one folder name are two repos" 0 '\[zebra\] meets its bar: 2 of 2 repos: app\(new\) app\(new\)' same_name

# --- the candidates file, and a profile that still has the section ---------------------------------
# gamma starts with candidates in the profile, as every repo did.
new_source gamma
printf '%s\n' "$T/gamma" >"$T/gamma-sources"
grun() { HARVEST_SOURCES=$T/gamma-sources HARVEST_STATE_DIR=$T/state3 HARVEST_IDEAS=$T/gamma-ideas run "$@"; }
candidates gamma '- KC-1 [open] 2026-12-01 (kit-dev:run-locally): written in the profile. Evidence: PR #1.' \
	'- 2026-11-30 (new): a zebra crossing, older format.'
t  "a profile that still has the section is flagged" 0 'Kit candidates are still in the profile on origin/main: they belong in \.claude/kit-candidates\.md now' grun
t  "…and its lines are still read"                  0 'NEW +KC-1 \[open\] 2026-12-01 \(kit-dev:run-locally\): written in the profile' grun
grun --mark-harvested >/dev/null
# to_file <repo> <line>...: write the candidates file, then commit and push.
to_file() {
	local repo=$T/$1; shift
	{ printf '# Kit candidates\n\n<!--\nThe format comment.\n-->\n\n'; printf '%s\n' "$@"; } >"$repo/.claude/kit-candidates.md"
	g "$repo" add -A && g "$repo" commit -qm "candidates file" && g "$repo" push -q origin main 2>/dev/null
}
# A new line in the file while the section is still there: both are one list.
to_file gamma '- KC-2 [open] 2026-12-03 (kit-ci:watch-pr-ci): written in the new file.'
t  "a new line in the candidates file is listed"    0 'NEW +KC-2 \[open\] 2026-12-03 \(kit-ci:watch-pr-ci\): written in the new file' grun
t  "…once, and the profile's harvested lines aren't new" 0 'Kit candidates to read \(1\):' grun
t  "…the candidates file is listed as a changed file" 0 '^  \.claude/kit-candidates\.md$' grun
t  "…the repo is still flagged: the section is still there" 0 'Kit candidates are still in the profile' grun
printf '[zebra]\nchange: x\nbar: 1\nrepos:\nmatch: zebra crossing\n\n[run-id]\nchange: y\nbar: 1\nrepos:\nmatch: written in the new file\n' >"$T/gamma-ideas"
t  "the ideas check reads the profile's section"    0 '\[zebra\] meets its bar: 1 of 1 repos: gamma\(new\)' grun
t  "…and the candidates file"                       0 '\[run-id\] meets its bar: 1 of 1 repos: gamma\(new\)' grun
grun --mark-harvested >/dev/null
# An ID used in the section and in the file is a DUP-ID.
to_file gamma '- KC-2 [open] 2026-12-03 (kit-ci:watch-pr-ci): written in the new file.' \
	'- KC-1 [open] 2026-12-04 (new): the file took a number the profile has.'
t  "an ID used in the profile and in the file is a DUP-ID" 0 'DUP-ID +KC-1: 2 lines use this ID' grun
grun --mark-harvested >/dev/null
# The move: the section leaves the profile, its lines join the file (the older one gets
# its ID, the duplicate the next number), as harvest-cleanup.sh's patch does it.
printf '# Project profile\n\n## Stack\n\nA thing.\n' >"$T/gamma/.claude/project-profile.md"
to_file gamma '- KC-2 [open] 2026-12-03 (kit-ci:watch-pr-ci): written in the new file.' \
	'- KC-3 [open] 2026-12-04 (new): the file took a number the profile has.' \
	'- KC-1 [open] 2026-12-01 (kit-dev:run-locally): written in the profile. Evidence: PR #1.' \
	'- KC-4 [open] 2026-11-30 (new): a zebra crossing, older format.'
t  "after the move, both files are listed as changed" 0 '^  \.claude/project-profile\.md$' grun
tn "…a moved line isn't NEW"                        0 'NEW +KC-(1|2) '                     grun
tn "…nor one that got its ID, or a new number, on the way" 0 'NEW +KC-(3|4) '             grun
tn "…and nothing else is listed to read"            0 'Kit candidates to read'            grun
tn "…the repo is no longer flagged"                 0 'still in the profile'              grun
t  "…the ideas check reads the moved lines from the file" 0 '\[zebra\] meets its bar: 1 of 1 repos: gamma\(new\)' grun
grun --mark-harvested >/dev/null
to_file gamma '- KC-2 [open] 2026-12-03 (kit-ci:watch-pr-ci): written in the new file.' \
	'- KC-3 [open] 2026-12-04 (new): the file took a number the profile has.' \
	'- KC-1 [open] 2026-12-01 (kit-dev:run-locally): written in the profile. Evidence: PR #1.' \
	'- KC-4 [open] 2026-11-30 (new): a zebra crossing, older format.' \
	'- KC-5 [open] 2026-12-06 (new): added after the move.'
t  "a repo with only the file: a new line is listed, with no profile change" 0 'NEW +KC-5 \[open\] 2026-12-06 \(new\): added after the move' grun
tn "…and the profile isn't among the changed files" 0 'project-profile'                   grun
# A line proposing a new skill: listed with its target, and an idea can match on the
# skill's name, which is in the target, not the lesson.
grun --mark-harvested >/dev/null
to_file gamma '- KC-2 [open] 2026-12-03 (kit-ci:watch-pr-ci): written in the new file.' \
	'- KC-3 [open] 2026-12-04 (new): the file took a number the profile has.' \
	'- KC-1 [open] 2026-12-01 (kit-dev:run-locally): written in the profile. Evidence: PR #1.' \
	'- KC-4 [open] 2026-11-30 (new): a zebra crossing, older format.' \
	'- KC-5 [open] 2026-12-06 (new): added after the move.' \
	'- KC-6 [open] 2026-12-06 (new: kit-testing:authz-matrix): role by procedure. Local skill: .claude/skills/authz-matrix/.'
t  "a line proposing a new skill is listed with the skill it names" 0 'NEW +KC-6 \[open\] 2026-12-06 \(new: kit-testing:authz-matrix\): role by procedure\.' grun
printf '[by-name]\nchange: x\nbar: 1\nrepos:\nmatch: ^new: kit-testing:authz-matrix \n' >"$T/gamma-ideas"
t  "…and an idea's pattern can match the name in its target" 0 '\[by-name\] meets its bar: 1 of 1 repos: gamma\(new\)' grun
# --since reads both files at the last commit before the date.
since() { grun --since 2000-01-01; }
t  "--since: everything in the file is new against an empty baseline" 0 'Kit candidates to read \(6\):' since

# --- local skills: duplicates of kit skills, and ones no harvest has decided ------------------------
new_source delta
printf '%s\n' "$T/delta" >"$T/delta-sources"
drun() { HARVEST_SOURCES=$T/delta-sources HARVEST_STATE_DIR=$T/state4 HARVEST_IDEAS=$T/none-ideas run "$@"; }
dlist=$T/state4/$(printf '%s' "$T/delta" | sed 's#^/##; s#[^A-Za-z0-9._-]#_#g').local-skills
local_skill() { # <repo> <name>...: add local skills, then commit and push
	local repo=$T/$1 n; shift
	for n in "$@"; do mkdir -p "$repo/.claude/skills/$n"; printf -- '---\nname: %s\ndescription: x\n---\n' "$n" >"$repo/.claude/skills/$n/SKILL.md"; done
	g "$repo" add -A && g "$repo" commit -qm "local skills" && g "$repo" push -q origin main 2>/dev/null
}
local_skill delta run-locally review-tests deploy authz-matrix authz mystery taken-skill
# delta enables kit-dev only: its review-tests shares a name with a skill of a plugin
# it doesn't load.
printf '{"enabledPlugins": {"kit-dev@agent-skills-kit": true, "kit-ci@agent-skills-kit": false}}\n' >"$T/delta/.claude/settings.json"
mkdir -p "$T/delta/.claude/skills/notes-only" && echo "no SKILL.md here" >"$T/delta/.claude/skills/notes-only/README.md"
to_file delta '- KC-1 [declined] 2026-12-01 (new: kit-testing:authz-matrix): a matrix. Local skill: .claude/skills/authz-matrix/. Evidence: PR #1.' \
	'- KC-2 [covered kit#60] 2026-12-02 (new: kit-dev:something-else): a routine the kit took under another name. Local skill: .claude/skills/taken-skill/.'
t  "a local skill with the name of a skill the repo loads is flagged as a duplicate" 0 '⚠ local skill run-locally has the name of kit-dev:run-locally, which the repo enables: both load there' drun
tn "a name shared with a plugin the repo doesn't enable isn't a duplicate" 0 'local skill review-tests has the name' drun
t  "…it's an ordinary local skill, undecided until the harvest lists it" 0 '● local skill review-tests: no harvest has decided it' drun
t  "a local skill a covered line names is flagged as taken, whatever name the kit gave it" 0 '⚠ local skill taken-skill: the kit took it \(KC-2 \[covered kit#60\]\)\. It goes once the repo has that release' drun
t  "a local skill no candidate line names is flagged as undecided" 0 '● local skill mystery: no harvest has decided it \(no candidate line names \.claude/skills/mystery/' drun
t  "…and so is one whose name only begins another's path" 0 '● local skill authz: no harvest has decided it' drun
tn "a local skill a candidate line names by path is decided, whatever the line's status" 0 'local skill authz-matrix' drun
t  "…and one not yet listed as project-only is still undecided" 0 '● local skill deploy: no harvest has decided it' drun
tn "a directory with no SKILL.md isn't a skill"    0 'local skill notes-only'                         drun
mkdir -p "$T/state4"; printf '# decided local skills\ndeploy   project-only: only this repo deploys this way\nmystery  proposed as the mystery-skill idea\ntaken-skill  project-only: KC-2 is about it, but it was never trimmed\nrun-locally  trimmed: KC-2 not this one\n' >"$dlist"
tn "a skill on the source's list is never flagged again" 0 'local skill deploy' drun
tn "…whatever decision the list records for it"    0 'local skill mystery'                drun
t  "…but a project-only entry, which may be older than the take, leaves a taken skill flagged" 0 '⚠ local skill taken-skill: the kit took it' drun
t  "…with the line that settles it if the repo keeps a trimmed one" 0 'gets a "taken-skill trimmed: KC-2 <why>" line in .*\.local-skills' drun
t  "a duplicate stays flagged even as trimmed: both load" 0 '⚠ local skill run-locally has the name of kit-dev:run-locally' drun
cp "$dlist" "$T/dlist.bak"; printf 'deploy project-only: x\ntaken-skill trimmed: KC-2 only its own facts left\n' >"$dlist"
tn "a taken skill listed as trimmed, with the line that took it, is settled" 0 'local skill taken-skill' drun
printf 'deploy project-only: x\ntaken-skill trimmed: KC-1, KC-20 of an earlier take\n' >"$dlist"
t  "…a later take, under another ID, is flagged again" 0 '⚠ local skill taken-skill: the kit took it \(KC-2 ' drun
printf 'deploy project-only: x\ntaken-skill trimmed: KC-1, KC-2 twice trimmed\n' >"$dlist"
tn "…and an entry can name more than one"          0 'local skill taken-skill' drun
cp "$T/dlist.bak" "$dlist"
t  "…the list is named in the flag for the others"  0 "local skill authz: .*and it isn.t in $dlist\\)\\. Sort it, then list it there with the decision" drun
printf 'gone-skill\n' >>"$dlist"
t  "a listed skill the repo no longer has is noted" 0 "ℹ $dlist lists gone-skill, which origin/main no longer has: remove the line" drun
tn "…and the comment line in the list isn't a name" 0 'lists #|lists project-only'       drun
# A list longer than a pipe holds (64 KB), its match on the first line: grep -q stops
# reading there, and under pipefail the writer it cut off made that "no match".
cp "$dlist" "$T/dlist.bak"
{ echo "deploy project-only: x"; awk 'BEGIN { pad = sprintf("%400s", ""); gsub(/ /, "x", pad); for (i = 0; i < 300; i++) print "gone" i pad }'; } >"$dlist"
tn "a skill at the top of a very long list is still found" 0 'local skill deploy' drun
cp "$T/dlist.bak" "$dlist"
# A skill only on an unmerged branch isn't the default branch's: not flagged yet.
g "$T/delta" switch -q -c feat-skill
local_skill delta branch-only 2>/dev/null; g "$T/delta" push -q origin feat-skill 2>/dev/null
g "$T/delta" switch -q main
tn "a local skill only on an unmerged branch isn't flagged" 0 'local skill branch-only'   drun
# Once the duplicate is deleted, its flag goes.
g "$T/delta" rm -rq .claude/skills/run-locally && g "$T/delta" commit -qm "use the kit's" && g "$T/delta" push -q origin main 2>/dev/null
tn "a duplicate that's been deleted is no longer flagged" 0 'local skill run-locally'     drun
g "$T/delta" rm -rq .claude/skills/taken-skill && g "$T/delta" commit -qm "the kit has it" && g "$T/delta" push -q origin main 2>/dev/null
tn "…nor a taken skill, once it's gone"             0 'the kit took it'                   drun
t  "…its line in the list is then noted as stale"   0 "lists taken-skill, which origin/main no longer has" drun
tn "a source with no local skills prints no flags"  0 'local skill'                       grun

# --- a local default branch that is behind its remote ---------------------------------------------
# epsilon's local main still has two lines with one ID; a clone fixed that on the remote.
# Found on a real repo: the scan read the stale local branch as the default branch.
new_source epsilon
printf '%s\n' "$T/epsilon" >"$T/epsilon-sources"
erun() { HARVEST_SOURCES=$T/epsilon-sources HARVEST_STATE_DIR=$T/state5 HARVEST_IDEAS=$T/none-ideas run "$@"; }
erun >/dev/null; erun --mark-harvested >/dev/null
candidates epsilon '- KC-1 [open] 2026-12-01 (new): the first line.' '- KC-1 [open] 2026-12-02 (new): the same ID again.'
git clone -q "$T/epsilon.git" "$T/epsilon-clone" && g "$T/epsilon-clone" switch -q main
candidates epsilon-clone '- KC-1 [open] 2026-12-01 (new): the first line.' '- KC-2 [open] 2026-12-02 (new): renumbered on the remote.'
g "$T/epsilon" fetch -q origin
behind() { g "$T/epsilon" rev-list --count main..origin/main; }
t  "(the fixture: local main is one commit behind its remote)" 0 '^1$'                    behind
tn "a stale local default branch's duplicate ID isn't reported" 0 'DUP-ID'                erun
t  "…the remote default branch's lines are"         0 'NEW +KC-2 \[open\] 2026-12-02 \(new\): renumbered on the remote\.$' erun
tn "…and none of them is marked as unmerged"        0 'only on'                           erun
# A branch with commits of its own is still read.
g "$T/epsilon" switch -q -c feat-own origin/main 2>/dev/null
candidates epsilon '- KC-1 [open] 2026-12-01 (new): the first line.' '- KC-2 [open] 2026-12-02 (new): renumbered on the remote.' '- KC-3 [open] 2026-12-03 (new): only on its branch.'
g "$T/epsilon" push -q origin feat-own 2>/dev/null; g "$T/epsilon" switch -q main
t  "a branch ahead of the default one is still read" 0 'NEW +KC-3 \[open\] .*only on its branch\. +\[only on: feat-own\]' erun

# --- harvest-scan.sh: a scan while an earlier one is still unmarked ----------------------------
# A harvest read one scan, then scanned again late; --mark-harvested marks the newest scan,
# so what landed since the first unmarked scan must be listed, by every later scan.
new_source zeta
printf '%s\n' "$T/zeta" >"$T/zeta-sources"
zrun() { HARVEST_SOURCES=$T/zeta-sources HARVEST_STATE_DIR=$T/state6 HARVEST_IDEAS=$T/none-ideas run "$@"; }
zout() { cat "$T/zeta.out"; }
tn "a first scan says nothing about an earlier one" 0 'NOT YET MARKED|not yet marked'    zrun
t  "scanned again, nothing new: it says so"         0 'nothing new to agent files since the first scan not yet marked' zrun
candidates zeta '- KC-1 [open] 2026-12-04 (kit-dev:wrap-up): a line written after the reading. Evidence: PR #5.'
zrun >"$T/zeta.out"
t  "a line added since: the warning"                0 'NEW SINCE THE FIRST SCAN NOT YET MARKED .*read or sort these before marking' zout
t  "…the commit, by hash and subject"               0 '^      commit [0-9a-f]+ candidates$' zout
t  "…and the line itself"                           0 '^      NEW +KC-1 \[open\] 2026-12-04 \(kit-dev:wrap-up\): a line written after the reading' zout
after_lists() { awk '/Kit candidates to read/ { a = NR } /NEW SINCE/ { b = NR } END { print (a > 0 && b > a) ? "after" : "not after" }' "$T/zeta.out"; }
t  "…after the source's other lists"                0 '^after$'                           after_lists
zrun >"$T/zeta.out"
t  "a third scan still lists what the second did"   0 '^      NEW +KC-1 \[open\]'          zout
zrun --mark-harvested >/dev/null
tn "after --mark-harvested there's nothing to compare with" 0 'NOT YET MARKED|not yet marked' zrun
candidates zeta '- KC-1 [open] 2026-12-04 (kit-dev:wrap-up): a line rewritten after the reading. Evidence: PR #5.'
zrun >"$T/zeta.out"
t  "an open line changed since is CHANGED"          0 '^      CHANGED +KC-1 \[open\] .*rewritten after the reading' zout
tn "…and isn't NEW"                                 0 '^      NEW '                         zout
candidates zeta '- KC-1 [open] 2026-12-04 (kit-dev:wrap-up): a line rewritten after the reading. Evidence: PR #5.' \
	'- 2026-12-05 (kit-dev:run-locally): an older-format line.' \
	'- KC-2 [open] 2026-12-05 (kit-ci:watch-pr-ci): one lesson.' '- KC-2 [open] 2026-12-05 (kit-ci:watch-pr-ci): another, same ID.' \
	'- KC-3 [maybe] 2026-12-05 (x): an unknown status.'
zrun >"$T/zeta.out"
t  "an older-format line: (no ID), and no status brackets" 0 '^      NEW +\(no ID\) 2026-12-05 \(kit-dev:run-locally\): an older-format line' zout
t  "an ID used twice is listed"                     0 '^      DUP-ID +KC-2'                zout
t  "a malformed line is listed"                     0 '^      MALFORMED +- KC-3 \[maybe\]'  zout
mkdir -p "$T/zeta/.claude/skills/probe" && printf -- '---\nname: probe\n---\n' >"$T/zeta/.claude/skills/probe/SKILL.md"
g "$T/zeta" add -A && g "$T/zeta" commit -qm "a local skill" && g "$T/zeta" push -q origin main 2>/dev/null
zrun >"$T/zeta.out"
t  "a commit to another agent file is listed too"   0 '^      commit [0-9a-f]+ a local skill$' zout
zrun --mark-harvested >/dev/null; zrun >/dev/null
candidates zeta '- KC-1 [open] 2026-12-04 (kit-dev:wrap-up): a line rewritten after the reading. Evidence: PR #5.' \
	'- 2026-12-05 (kit-dev:run-locally): an older-format line.' \
	'- KC-2 [open] 2026-12-05 (kit-ci:watch-pr-ci): one lesson.' '- KC-2 [open] 2026-12-05 (kit-ci:watch-pr-ci): another, same ID.' \
	'- KC-3 [maybe] 2026-12-05 (x): an unknown status.' '- KC-4 [open] 2026-12-06 (kit-dev:wrap-up): after a second mark.'
zrun >"$T/zeta.out"
t  "after a mark: the new line"                     0 '^      NEW +KC-4 \[open\]'          zout
tn "…not a malformed line the marked scan already had" 0 '^      MALFORMED'                 zout
tn "…nor an ID it already used twice"               0 '^      DUP-ID'                     zout
# A branch merged into main, then its line reworded on main: only main's version is read.
g "$T/zeta" switch -q -c feat
candidates zeta '- KC-1 [open] 2026-12-04 (kit-dev:wrap-up): a line rewritten after the reading. Evidence: PR #5.' \
	'- KC-5 [open] 2026-12-07 (kit-dev:wrap-up): the branch text.'
g "$T/zeta" push -q origin feat 2>/dev/null; g "$T/zeta" switch -q main; g "$T/zeta" merge -q --ff-only feat
candidates zeta '- KC-1 [open] 2026-12-04 (kit-dev:wrap-up): a line rewritten after the reading. Evidence: PR #5.' \
	'- KC-5 [open] 2026-12-07 (kit-dev:wrap-up): the main text.'
zrun >"$T/zeta.out"
t  "a merged branch: the default branch's text"     0 'KC-5 \[open\] 2026-12-07 \(kit-dev:wrap-up\): the main text' zout
tn "…not the merged branch's older one"             0 'the branch text'                   zout
candidates zeta '- KC-6 [open] 2026-12-08 (kit-ci:watch-pr-ci): before a --since scan.'
t  "a --since scan lists them too"                  0 '^      NEW +KC-6 \[open\]'          zrun --since 2000-01-01
for f in "$T"/state6/*.unmarked; do echo 0123456789abcdef0123456789abcdef01234567 >"$f"; done
t  "a record naming no commit the repo has: it says what can't be told" 0 'names no commit this repo has' zrun
zrun --mark-harvested >/dev/null
unmarked_left() { ls "$T/state6"; }
tn "--mark-harvested removes the unmarked record"   0 '\.unmarked$'                       unmarked_left

# Duplicates the base already had, and commits with no candidate line.
new_source eta
printf '%s\n' "$T/eta" >"$T/eta-sources"
hrun() { HARVEST_SOURCES=$T/eta-sources HARVEST_STATE_DIR=$T/state7 HARVEST_IDEAS=$T/none-ideas run "$@"; }
hout() { cat "$T/eta.out"; }
candidates eta '- KC-1 [open] 2026-12-01 (kit-dev:wrap-up): lesson A.' '- KC-1 [open] 2026-12-02 (kit-dev:wrap-up): lesson A2.' \
	'- KC-7 [open] 2026-12-01 (kit-dev:run-locally): lesson X.'
g "$T/eta" switch -q -c reword
candidates eta '- KC-1 [open] 2026-12-01 (kit-dev:wrap-up): lesson A.' '- KC-1 [open] 2026-12-02 (kit-dev:wrap-up): lesson A2.' \
	'- KC-7 [open] 2026-12-01 (kit-dev:run-locally): lesson X, reworded on a branch.'
g "$T/eta" push -q origin reword 2>/dev/null; g "$T/eta" switch -q main
hrun >/dev/null; hrun --mark-harvested >/dev/null; hrun >/dev/null
mkdir -p "$T/eta/.claude/skills/probe" && printf -- '---\nname: probe\n---\n' >"$T/eta/.claude/skills/probe/SKILL.md"
g "$T/eta" add -A && g "$T/eta" commit -qm "a local skill" && g "$T/eta" push -q origin main 2>/dev/null
hrun >"$T/eta.out"
t  "only another agent file changed: the commit is listed" 0 '^      commit [0-9a-f]+ a local skill$' hout
tn "…with no candidate line"                        0 '^      (NEW|CHANGED|DUP-ID|MALFORMED) ' hout
tn "…and an ID the base already used twice isn't"   0 'KC-1'                              sh -c "grep -A9 'NEW SINCE' '$T/eta.out'"
candidates eta '- KC-1 [open] 2026-12-01 (kit-dev:wrap-up): lesson A.' '- KC-1 [open] 2026-12-02 (kit-dev:wrap-up): lesson A2.' \
	'- KC-7 [open] 2026-12-01 (kit-dev:run-locally): lesson X.' \
	'- KC-1 [open] 2026-12-05 (kit-ci:watch-pr-ci): a third line on that ID.' \
	'- KC-7 [open] 2026-12-06 (kit-ci:watch-pr-ci): a second line on an ID a branch reworded.'
hrun >"$T/eta.out"
t  "a third line on an ID the base used twice is listed" 0 '^      DUP-ID +KC-1: reuses an ID an earlier line had: a third line on that ID' hout
t  "…with the count that grew"                      0 '^      DUP-ID +KC-1: 3 lines use this ID' hout
t  "a reworded line on another branch doesn't hide a new duplicate" 0 '^      DUP-ID +KC-7: reuses an ID an earlier line had: a second line' hout
t  "…nor its count, which no single base tip had"   0 '^      DUP-ID +KC-7: 2 lines use this ID' hout

# --- arguments and setup -----------------------------------------------------------------------
t  "an unknown argument"                            2 'usage'                             run --nope
no_sources() { HARVEST_SOURCES=$T/none run; }
t  "no sources file"                                1 'no .*none file'                    no_sources
printf '%s\n' "$T/not-a-repo" >"$T/bad-sources"
bad_source() { HARVEST_SOURCES=$T/bad-sources run; }
mkdir -p "$T/not-a-repo"
t  "a source that isn't a git repo"                 0 'not a git repo'                    bad_source

done_testing
