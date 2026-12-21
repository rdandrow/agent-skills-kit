#!/usr/bin/env bash
# Cases for scripts/review-stamp.sh, in a throwaway repo with a bare remote. The
# records go to a directory in $T, never the real clone's.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
rs=$KIT/scripts/review-stamp.sh
export KIT_REVIEW_STAMPS=$T/stamps
export REVIEW_STAMP_TODAY=2026-01-02
g() { git -c user.name=t -c user.email=t@example.invalid "$@"; }
commit() { mkdir -p "$(dirname "$2")"; printf '%s\n' "$3" >>"$2"; g add -A; g commit -qm "$1"; }

git init -q --bare "$T/remote.git"
git init -q -b main "$T/repo"
cd "$T/repo" || exit 2
commit "start" README.md "hello"
git remote add origin "$T/remote.git"
git push -q origin main 2>/dev/null
git remote set-head origin main
git switch -q -c topic
commit "first change" scripts/a.sh "echo a"
commit "second change" plugins/p/skill.md "words"
first=$(git rev-parse HEAD)

# --- --list before any round ------------------------------------------------------------
t  "list: with no record, every commit has no round"      0 '^  [0-9a-f]+ no round  first change$' "$rs" --list
t  "list: …and it says none is recorded"                  0 '^  \(none recorded\)$'   "$rs" --list
t  "list: …with what a commit touches under it"           0 '^      touches: plugins/p/skill\.md$' "$rs" --list
t  "list: …and the count on its last line"                0 '^2 commit\(s\), 2 read by no round$' "$rs" --list
t  "list: the header names the branch"                    0 '^Review rounds on topic \('   "$rs" --list
tn "list: the base's own commit isn't listed"             0 ' start$'                 "$rs" --list
tn "list: nothing is written by a list"                   0 'stamps'                  ls "$T"

# --- --record ---------------------------------------------------------------------------
t  "record: a three-dot range is recorded from the merge base" 0 '^✔ review-stamp: recorded a high round on topic: [0-9a-f]+\.\.\.[0-9a-f]+ \(2 commit\(s\)\)$' "$rs" --record high origin/main...HEAD
t  "record: …and the override date is said"               0 'the date is REVIEW_STAMP_TODAY \(2026-01-02\)' "$rs" --record low origin/main...HEAD
head -1 "$KIT_REVIEW_STAMPS/rounds" >"$T/one"; cp "$T/one" "$KIT_REVIEW_STAMPS/rounds"
line() { cat -t "$KIT_REVIEW_STAMPS/rounds"; }
t  "record: the line holds branch, end, start, level, date" 0 "^topic\\^I$first\\^I$(git rev-parse origin/main)\\^Ihigh\\^I2026-01-02\$" line
t  "list: both commits now belong to round 1"             0 '^  [0-9a-f]+ round 1  second change$' "$rs" --list
t  "list: …the first one too"                             0 '^  [0-9a-f]+ round 1  first change$' "$rs" --list
t  "list: …and the round's line gives level, range, date" 0 '^  round 1: high [0-9a-f]+\.\.\.[0-9a-f]+ \(2026-01-02\)$' "$rs" --list
t  "list: …and none is unread"                            0 '^2 commit\(s\), 0 read by no round$' "$rs" --list
commit "a fix" scripts/a.sh "echo fixed"
t  "list: a commit after the round has no round"          0 '^  [0-9a-f]+ no round  a fix$' "$rs" --list
t  "list: …and is the one counted"                        0 '^3 commit\(s\), 1 read by no round$' "$rs" --list
t  "record: a two-dot range starts at its left side"      0 'recorded a medium round on topic: [0-9a-f]+\.\.\.[0-9a-f]+ \(1 commit\(s\)\)' "$rs" --record medium "$first..HEAD"
t  "list: the fix belongs to round 2"                     0 '^  [0-9a-f]+ round 2  a fix$' "$rs" --list
tn "list: …and the first round's commits stay in round 1" 0 'round 2  first change'  "$rs" --list
git switch -q main
commit "main moves on" README.md "more"
t  "record: from another checkout, the branch is the range's right side" 0 'recorded a high round on topic: ' "$rs" --record high origin/main...topic
t  "record: three dots start where the branch left the left side, not at its tip" 0 'recorded a low round on topic: [0-9a-f]+\.\.\.[0-9a-f]+ \(3 commit\(s\)\)' "$rs" --record low main...topic
git switch -q topic
t  "list: a later round over commits an earlier one read is still shown" 0 '^  round 4: low ' "$rs" --list
t  "list: …while each commit keeps the first round that read it" 0 '^  [0-9a-f]+ round 1  first change$' "$rs" --list
cp "$KIT_REVIEW_STAMPS/rounds" "$T/rounds.kept"
printf 'child\t%s\t%s\tmedium\t2026-01-02\n' "$(git rev-parse HEAD)" "$(git rev-parse origin/main)" >>"$KIT_REVIEW_STAMPS/rounds"
tn "list: another branch's round over commits already read isn't shown here" 0 '^  round 5: ' "$rs" --list
t  "list: a commit id with its branch's name shows that branch's own rounds, as on the branch" 0 '^  round 4: low ' "$rs" --list origin/main "$(git rev-parse topic)" topic
tn "list: …which the id alone can't tell"                 0 '^  round 4: '           "$rs" --list origin/main "$(git rev-parse topic)"
t  "list: …and this branch's own are, as before"         0 '^  round 4: low '        "$rs" --list
cp "$T/rounds.kept" "$KIT_REVIEW_STAMPS/rounds"
t  "record: a level it doesn't know is refused"           2 "unknown level 'big'"     "$rs" --record big origin/main...HEAD
t  "record: text with no dots isn't a range"              2 "'HEAD' isn't a range"    "$rs" --record high HEAD
t  "record: a side that names no commit is refused"       2 "'nope' names no commit"  "$rs" --record high nope...HEAD
t  "record: …the right side too"                          2 "'nope' names no commit"  "$rs" --record high HEAD...nope
t  "record: an empty range is refused"                    2 "holds no commit: nothing was reviewed" "$rs" --record high HEAD...HEAD
t  "record: a range written backwards is refused"         2 "isn't behind"            "$rs" --record high HEAD..origin/main
t  "record: a missing side is refused"                    2 "needs a commit on both sides" "$rs" --record high ...HEAD
bad_date() { REVIEW_STAMP_TODAY=tomorrow "$rs" --record high origin/main...HEAD; }
t  "record: a date override in another form is refused"   2 'REVIEW_STAMP_TODAY must be YYYY-MM-DD' bad_date
count() { wc -l <"$KIT_REVIEW_STAMPS/rounds" | tr -d ' '; }
t  "record: a refused record writes no line"              0 '^4$'                     count

# --- a round covers its own range only -------------------------------------------------------
cp "$KIT_REVIEW_STAMPS/rounds" "$T/rounds.kept"
printf 'topic\t%s\t%s\thigh\t2026-01-02\n' "$(git rev-parse HEAD)" "$first" >"$KIT_REVIEW_STAMPS/rounds"
t  "list: a commit before a round's start isn't in that round" 0 '^  [0-9a-f]+ no round  first change$' "$rs" --list
t  "list: …while the one inside it is, as round 1"          0 '^  [0-9a-f]+ round 1  a fix$' "$rs" --list
t  "unread: a commit before a round's start is still unread" 0 '^[0-9a-f]+ first change$' "$rs" --unread origin/main HEAD
cp "$T/rounds.kept" "$KIT_REVIEW_STAMPS/rounds"

# --- a rewritten commit, and records from elsewhere ---------------------------------------
old_tip=$(git rev-parse HEAD)
g commit -q --amend -m "a fix, amended"
t  "list: an amended commit is one no round read"         0 '^  [0-9a-f]+ no round  a fix, amended$' "$rs" --list
t  "list: …and the commits before it keep the round whose last commit it replaced" 0 '^  [0-9a-f]+ round 1  second change$' "$rs" --list
cp "$KIT_REVIEW_STAMPS/rounds" "$T/rounds.kept"
printf 'elsewhere\t%s\t%s\thigh\t2026-01-02\n' "$old_tip" "$(git rev-parse origin/main)" >"$KIT_REVIEW_STAMPS/rounds"
t  "list: a round whose last commit was amended away still counts for the rest" 0 '^  [0-9a-f]+ round 1  second change$' "$rs" --list
t  "list: …and is shown as a round, whichever branch it names"                     0 '^  round 1: high '       "$rs" --list
t  "list: …with only the amended commit unread"           0 '^3 commit\(s\), 1 read by no round$' "$rs" --list
printf 'topic\t%s\t%s\thigh\t2026-01-02\n' "$(git rev-parse main)" "$(git rev-parse origin/main)" >"$KIT_REVIEW_STAMPS/rounds"
t  "list: a round that read none of these commits isn't shown" 0 '^  \(none recorded\)$' "$rs" --list
cp "$T/rounds.kept" "$KIT_REVIEW_STAMPS/rounds"
printf 'other\t%s\t%s\thigh\t2026-01-01\n' 1111111111111111111111111111111111111111 2222222222222222222222222222222222222222 >>"$KIT_REVIEW_STAMPS/rounds"
t  "list: a record whose commits aren't here is passed over" 0 '^3 commit\(s\), 1 read by no round$' "$rs" --list

# --- --list <base>, and no default branch -------------------------------------------------
t  "list: a named base narrows the list"                  0 '^1 commit\(s\), 1 read by no round$' "$rs" --list "$first"
t  "list: a base that names no commit is refused"         2 "'nope' names no commit"  "$rs" --list nope
git remote set-head origin -d; git update-ref -d refs/remotes/origin/main
t  "list: with no default branch on origin it asks for the base" 2 'no default branch on origin to compare with: name the base' "$rs" --list
git fetch -q origin; git remote set-head origin main

# --- --unread -----------------------------------------------------------------------------
commit "a doc line" docs/x.md "words"
commit "a local skill" .claude/skills/s/SKILL.md "words"
t  "unread: an unread commit under scripts/ is printed"   0 '^[0-9a-f]+ a fix, amended$' "$rs" --unread origin/main HEAD
t  "unread: …and one under .claude/"                      0 '^[0-9a-f]+ a local skill$' "$rs" --unread origin/main HEAD
tn "unread: one outside the three directories isn't"      0 'a doc line'              "$rs" --unread origin/main HEAD
tn "unread: a commit a round read isn't"                  0 'first change'            "$rs" --unread origin/main HEAD
t  "unread: a tip that names no commit is refused"        2 "'nope' names no commit"  "$rs" --unread origin/main nope
in_sub() { (cd scripts && "$rs" --unread origin/main HEAD); }
t  "unread: from a subdirectory the three directories are still the repo's" 0 '^[0-9a-f]+ a fix, amended$' in_sub
literal() { GIT_LITERAL_PATHSPECS=1 "$rs" --unread origin/main HEAD; }
t  "unread: with git's literal pathspecs set the directories still match" 0 '^[0-9a-f]+ a fix, amended$' literal
t  "unread: it needs both arguments"                      2 '^usage: review-stamp\.sh' "$rs" --unread origin/main

# --- merges --------------------------------------------------------------------------------
# A second repo: main and the branch change the same line, and the merge is resolved by hand.
git init -q -b trunk "$T/merges"; git init -q --bare "$T/merges.git"
cp -R "$KIT_REVIEW_STAMPS" "$T/stamps.kept"; : >"$KIT_REVIEW_STAMPS/rounds"
cd "$T/merges" || exit 2
commit "start" scripts/a.sh "one"
git remote add origin "$T/merges.git"; git push -q origin trunk 2>/dev/null; git remote set-head origin trunk
git switch -q -c clash
commit "their file" scripts/theirs.sh "x"; printf 'branch\n' >scripts/a.sh; g commit -qam "branch edit"
git switch -q trunk; printf 'trunk\n' >scripts/a.sh; g commit -qam "trunk edit"; git push -q origin trunk 2>/dev/null
git switch -q clash
g merge trunk >/dev/null 2>&1; printf 'by hand\n' >scripts/a.sh; g add -A; g commit -qm "merge resolved by hand"
t  "merge: a conflict resolved by hand is named by --unread" 0 '^[0-9a-f]+ merge resolved by hand$' "$rs" --unread origin/trunk HEAD
t  "merge: …and --list says what the merge brought in"    0 '^      touches: scripts/a\.sh$' "$rs" --list
t  "merge: the default branch is the one origin/HEAD names, whatever it's called" 0 '^3 commit\(s\), 3 read by no round$' "$rs" --list
"$rs" --record high origin/trunk...HEAD >/dev/null
tn "merge: …and one a round read isn't named"             0 'merge resolved by hand'  "$rs" --unread origin/trunk HEAD
: >"$KIT_REVIEW_STAMPS/rounds"
git switch -q trunk; commit "trunk moves" scripts/trunk.sh "x"; git push -q origin trunk 2>/dev/null
git switch -q clash; g merge -q --no-edit -m "merge git made" trunk
# A git older than 2.35 has no --remerge-diff, and names every merge: these two can't pass there.
remerge=1; git show --remerge-diff --format= --name-only HEAD >/dev/null 2>&1 || { remerge=0; echo "  ⚠ skipped two cases: this git has no --remerge-diff"; }
[ "$remerge" -eq 0 ] || tn "merge: one git made by itself isn't named"            0 'merge git made'          "$rs" --unread origin/trunk HEAD
t  "merge: …while --list shows it with no round and what it brought in" 0 '^      touches: scripts/trunk\.sh$' "$rs" --list
git switch -q trunk; commit "trunk doc" docs/d.md "one"; git push -q origin trunk 2>/dev/null
git switch -q clash; g merge -q --no-commit trunk >/dev/null 2>&1; echo more >>docs/d.md; g add -A; g commit -qm "merge with a doc edit"
[ "$remerge" -eq 0 ] || tn "merge: a hand edit outside the three directories isn't named" 0 'merge with a doc edit' "$rs" --unread origin/trunk HEAD
git switch -q trunk; printf 'trunk again\n' >scripts/a.sh; g commit -qam "trunk again"; git push -q origin trunk 2>/dev/null
git switch -q clash; g merge trunk >/dev/null 2>&1; git checkout -q --theirs scripts/a.sh; git rm -qf scripts/theirs.sh; g add -A; g commit -qm "merge that took trunk's side"
t  "merge: one that kept only the other side is named"    0 "^[0-9a-f]+ merge that took trunk's side\$" "$rs" --unread origin/trunk HEAD
t  "merge: …and so are the branch's commits it dropped"   0 '^[0-9a-f]+ their file$'  "$rs" --unread origin/trunk HEAD
git switch -q -c two trunk; commit "two" scripts/two.sh x; git switch -q -c three trunk; commit "three" scripts/three.sh x
git switch -q -c octo trunk; commit "octo's own" docs/o.md x; g merge -q -m "three at once" two three >/dev/null 2>&1
t  "merge: one of more than two parents is named when it brings in files there" 0 '^[0-9a-f]+ three at once$' "$rs" --unread origin/trunk HEAD
git switch -q -c doc1 trunk; commit "doc1" docs/1.md x; git switch -q -c doc2 trunk; commit "doc2" docs/2.md x
git switch -q -c octodoc trunk; commit "octodoc's own" docs/3.md x; g merge -q -m "three docs at once" doc1 doc2 >/dev/null 2>&1
tn "merge: …and not when it brings in only docs"          0 'three docs at once'      "$rs" --unread origin/trunk HEAD
t  "merge: …which was a merge of three"                   0 '^3$' sh -c 'git log -1 --format=%P | wc -w | tr -d " "'

mkdir "$T/oldbin"; old_git=$(type -P git)
# shellcheck disable=SC2016  # the stub expands these, not this file
printf '#!/bin/sh\nfor a; do [ "$a" != --remerge-diff ] || { echo "fatal: unrecognized argument: $a" >&2; exit 128; }; done\nexec "%s" "$@"\n' "$old_git" >"$T/oldbin/git"; chmod +x "$T/oldbin/git"
old() { PATH=$T/oldbin:$PATH "$rs" --unread origin/trunk clash; }
t  "merge: a git with no --remerge-diff names every merge" 0 '^[0-9a-f]+ merge git made$' old
t  "merge: …and still names the other commits"            0 '^[0-9a-f]+ their file$'  old

# --- the tip --list is given, and a detached checkout --------------------------------------
tip=$(git rev-parse clash)
git switch -q trunk
t  "list: a named tip is listed, not the checkout"        0 "^  [0-9a-f]+ no round  merge that took trunk's side\$" "$rs" --list origin/trunk "$tip"
t  "list: …and a tip that names no commit is refused"     2 "'nope' names no commit"  "$rs" --list origin/trunk nope
t  "list: four arguments are a usage error"               2 '^usage: review-stamp\.sh' "$rs" --list a b c d
git switch -q --detach clash
t  "record: with no branch checked out the round says so" 0 'recorded a low round on \(detached\): ' "$rs" --record low origin/trunk...HEAD

# --- git calls don't grow with the records -------------------------------------------------
mkdir "$T/bin"; real_git=$(type -P git)
printf '#!/bin/sh\necho x >>"%s/calls"\nexec "%s" "$@"\n' "$T" "$real_git" >"$T/bin/git"; chmod +x "$T/bin/git"
calls() { : >"$T/calls"; PATH=$T/bin:$PATH "$rs" "$@" >/dev/null || return 9; wc -l <"$T/calls" | tr -d ' '; }
old_end=$(git rev-parse origin/trunk); old_start=$(git rev-parse origin/trunk~1)
grown() { # the same calls with one old record as with sixty
	local a b
	printf 'old\t%s\t%s\thigh\t2026-01-02\n' "$old_end" "$old_start" >"$KIT_REVIEW_STAMPS/rounds"
	a=$(calls "$@") || return 9
	for _ in 1 2 3 4 5 6; do for _ in 1 2 3 4 5 6 7 8 9 10; do head -1 "$KIT_REVIEW_STAMPS/rounds"; done; done >"$T/sixty"
	cp "$T/sixty" "$KIT_REVIEW_STAMPS/rounds"
	b=$(calls "$@") || return 9
	[ "$a" -gt 0 ] && [ "$a" = "$b" ] && echo "same calls"
}
t  "unread: old records cost no more git calls"           0 '^same calls$' grown --unread origin/trunk HEAD
t  "list: …nor there"                                     0 '^same calls$' grown --list
cd "$T/repo" || exit 2
rm -rf "$KIT_REVIEW_STAMPS"; mv "$T/stamps.kept" "$KIT_REVIEW_STAMPS"

# --- the record file, and arguments -------------------------------------------------------
mv "$KIT_REVIEW_STAMPS/rounds" "$T/rounds.away"; mkdir "$KIT_REVIEW_STAMPS/rounds"
t  "a record file it can't read stops the list"           2 "can't read .*/rounds"    "$rs" --list
t  "…and --unread, which must not answer \"none\""        2 "can't read .*/rounds"    "$rs" --unread origin/main HEAD
t  "…and a record it can't write is refused"              2 "can't write .*/rounds"   "$rs" --record high origin/main...HEAD
rmdir "$KIT_REVIEW_STAMPS/rounds"; mv "$T/rounds.away" "$KIT_REVIEW_STAMPS/rounds"
t  "no argument is a usage error"                         2 '^usage: review-stamp\.sh' "$rs"
t  "an unknown one is refused"                            2 'unknown argument: --all' "$rs" --all
t  "--help prints the header down to the exit codes"      0 'Exit: 0 done'            "$rs" --help
outside() { cd "$T" && "$rs" --list; }
t  "outside a repository it says so"                      2 'not a git repository'    outside
real() { ( unset KIT_REVIEW_STAMPS; "$rs" --record high origin/main...HEAD >/dev/null; ls "$(git rev-parse --git-common-dir)/kit-review-stamps" ); }
t  "without the override the records go in the clone's git directory" 0 '^rounds$'  real

done_testing
