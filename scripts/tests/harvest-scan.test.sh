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
t  "an indented line continues the one above"       0 'an older line that wraps onto a second line\. Evidence: PR #3\.$' parse
t  "an unknown status is malformed"                 0 $'^BAD\t.*KC-6 \\[maybe\\]'          parse
t  "a line in neither format is malformed"          0 $'^BAD\t.*just a sentence'           parse
tn "lines inside the format comment are skipped"    0 'inside the comment'                parse
tn "lines under another heading are skipped"        0 'another heading'                   parse
tn "'none yet' is skipped"                          0 'none yet'                          parse
count() { "$cand" parse <"$T/profile.md" | wc -l | tr -d ' '; }
t  "six lines, no more"                             0 '^6$'                               count
t  "no section: no rows"                            0 '^$'                                sh -c "printf '## Stack\n\nx\n' | '$cand' parse"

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
t  "diff of nothing against a profile: all NEW"     0 $'^NEW\tKC-3'                       sh -c ": >'$T/empty.tsv'; '$cand' diff '$T/empty.tsv' '$T/old.tsv'"
t  "diff with a missing file"                       2 "can't read"                        "$cand" diff "$T/old.tsv" "$T/nope.tsv"
t  "no mode"                                        2 'usage'                             "$cand"
t  "parse takes no arguments"                       2 'usage'                             "$cand" parse extra

# --- harvest-scan.sh: files and candidates ------------------------------------------------------
run() { (cd "$KIT" && "$scan" "$@"); }
t  "a first scan lists the changed profile"         0 '\.claude/project-profile\.md'      run
t  "…with no baseline: diff from none"              0 'diff from: none \(new since baseline\)' run
t  "…and saves the branch tips as pending"          0 'saved this scan.s branch tips as pending' run
state_files() { ls "$HARVEST_STATE_DIR"; }
t  "…in the state dir it was given, not the kit's"  0 'alpha\.pending'                    state_files
t  "--mark-harvested promotes them"                 0 'alpha: marked harvested \([0-9]+ branch tips\)' run --mark-harvested
t  "nothing new since: no committed changes"        0 'alpha .*\n?.*' run
nothing() { run | grep -A3 "alpha (since" | grep -c 'no committed changes'; }
t  "…for that source"                               0 '^1$'                               nothing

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
candidates beta '- KC-1 [declined] 2026-12-04 (new): an authorization matrix.'
t  "a declined line isn't evidence"                 0 '0 of 2 ideas meet their bar'       run
candidates beta '- KC-1 [deferred] 2026-12-04 (new): an authorization matrix.'
t  "a deferred line is evidence"                    0 '1 of 2 ideas meet their bar'       run
printf '[broken]\nchange: no bar or match\n' >>"$HARVEST_IDEAS"
t  "an idea without bar: or match: is flagged"      0 '\[broken\] needs both bar: and match:' run
printf 'stray text\n' >>"$HARVEST_IDEAS"
t  "an unreadable line is flagged, not skipped"     0 'unreadable line: stray text'       run
rm -f "$HARVEST_IDEAS"
tn "no ideas file: no ideas section"                0 'deferred ideas'                    run

# --- arguments and setup -----------------------------------------------------------------------
t  "an unknown argument"                            2 'usage'                             run --nope
no_sources() { HARVEST_SOURCES=$T/none run; }
t  "no sources file"                                1 'no .*none file'                    no_sources
printf '%s\n' "$T/not-a-repo" >"$T/bad-sources"
bad_source() { HARVEST_SOURCES=$T/bad-sources run; }
mkdir -p "$T/not-a-repo"
t  "a source that isn't a git repo"                 0 'not a git repo'                    bad_source

done_testing
