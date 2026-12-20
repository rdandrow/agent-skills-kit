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
