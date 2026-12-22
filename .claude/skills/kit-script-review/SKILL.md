---
name: kit-script-review
description: Checklist for writing or changing a shell or awk script in this repo (scripts/, scripts/hooks/, .claude/hooks/, .claude/skills/*/, the scripts shipped inside plugin skills, and eval fixtures), built from what /code-review kept finding after the fact. Covers portability between macOS and Linux tools, failing closed, state leaking in from the environment, test fixtures that trip the checks they sit beside, and proving each test case can fail with scripts/tests/prove.sh. Use before writing a script, before /code-review on a branch that changes one, and when a review finds a shell bug, to add the trap here.
---

Every `/code-review` of a script branch in this repo found real bugs, and most fell
into the classes below. Go through the list **while writing**, not after review, then
prove the cases can fail (the last section). CLAUDE.md's **Before opening a PR** still
applies in full.

## 1. Portability: macOS and GitHub's Ubuntu runner

The required check runs on Linux with GNU tools; most local runs are macOS with BSD
tools and bash 3.2 (a second CI job runs the script tests there, but isn't required).

- **bash 3.2:** no associative arrays (`declare -A`), no `${var,,}`, no `mapfile`, no
  `|&`, no negative array indexes. `local -a x=()` and `read -r -a` are fine.
- **Run `/bin/bash -n <script>` after each edit** (macOS's bash 3.2; a newer bash
  in `PATH` accepts what 3.2 refuses). An apostrophe inside an awk program's single
  quotes ends it, and ShellCheck reports it far from the cause; kit#72 hit it: "Ruby's" in an
  awk message string. The syntax check showed it in a second. It doesn't show the
  next trap (a substitution's body is parsed only when it runs: `-n` exits 0), so
  run the script's test file too.
- **bash 3.2 reads an apostrophe in a comment inside `$( … )` or `<( … )` as an open
  quote** ("bad substitution: no closing `)`"). A newer bash, and `bash -n` run with
  one, accept it, so only the macOS system bash shows it. Keep comments out of
  substitutions, or out of apostrophes. (A comment in `check.sh`'s step-citation
  loop broke every case in its test file.)
- **`awk 'FNR == NR'`** treats the second file as the first when the first is empty, or
  when both arguments are the same file. Read the first file in `BEGIN` with
  `getline` instead. (It hid every first-ever Kit candidate until a test caught it.)
- **`IGNORECASE`** is gawk-only, and **`tolower()` on a regex** flips escapes (`\S`
  becomes `\s`). Lowercase the text, not the pattern, or match with `grep -Ei`.
- **GNU `xargs`** runs `echo` from `PATH` when given no command. A test that builds a
  stripped `PATH` must include `echo` (find tools with `type -P`: `command -v printf`
  returns the builtin's name).
- **`sed -i`** differs (`sed -i ''` on macOS). Write to a temp file and `cat` it back, or
  use another tool.
- **`tar -cf - | tar -xf -`:** the reader stops at the end-of-archive mark and the
  writer can die of a closed pipe while sending its padding ("tar: Write error"; it
  failed `prove.sh` under `pipefail` on the macOS runner, never locally). Drain the
  rest: `| (tar -xf - -C "$d"; rc=$?; cat >/dev/null; exit $rc)`.
- **Name clashes inside one script:** a new `state` variable in an embedded Python or
  awk program can shadow an existing one. Search the whole script for the name first.

## 2. Fail closed

- **`set -e` and pipes:** a failing command early in a pipe ends the script (with
  `pipefail`), skipping every later source or step. Decide per call: guard it
  (`|| true` with a reason) or let it stop, and test the case (a deleted file, a
  missing ref).
- **`printf … | grep -q` under `pipefail` can report a match as none:** grep exits at the
  first match, the writer dies of the closed pipe, and the pipe fails. It showed with a
  match on line 1 of more than 64 KB, every time. Write `grep -q … <<<"$text"`.
  (ShellCheck 0.12.0's SC2337; it flagged nine lines here the day Homebrew installed it.)
- **A check that can't run must not pass.** A missing tool, an unreadable file, or a
  failed refresh exits non-zero, or prints a status that says it's stale ("ok (cache)").
  Never print the normal green line.
- **A loop fed by `< <(cmd)` never sees `cmd` fail**, so a check written that way
  passes when its awk can't run. Capture the output first (`out=$(cmd) || err …`),
  then loop over `<<<"$out"`. (`check.sh`'s plain-YAML check, found by kit#72's audit;
  its case swaps in an awk that fails for that one program. `check.sh` has more
  loops of this shape, over `git ls-files`, `sed`, `jq`, and `find`: change each
  with the next edit to its check.)
- **Normalize an input before it branches, not in one branch.** `audit-claims.sh`
  squeezed doubled slashes only in its absolute-path branch, so a relative
  `plugins//x` matched no plugin and was called free (kit#77's audit).
- **Validate inputs a later step trusts:** numbers (`bar: two` read as 0), regexes
  (`grep -E` exits 2 on a bad one: test it first), every argument, not only `$1`, and a list that can hold one name twice (a check run again: say which run counts, and that a pass never hides a failure; kit#91's audit).
- **A check that stands in for a parser is run beside the real one** on each
  whitespace variant: a tab for each space, several spaces, nothing at all. Two
  review rounds found gaps in `check.sh`'s plain-YAML check (a tab before `#`,
  spaces before the value, `-` and a tab) that feeding the same lines to Ruby's
  YAML would have shown in a minute. Compare the value the parser returns with
  the text, too, not only whether it parses: `true`, `~`, and `123` parse, as
  something other than text.
- **Two readers of one file must agree before anything is deleted.** When one tool
  finds a section and another reads its lines, a difference between them (CRLF, a
  trailing form feed, a looser regex) makes the first delete what the second never
  saw. Count what the range holds against what was read, and leave it alone on a
  mismatch. (The cleanup's Python found a profile heading the awk parser missed, and
  its patch deleted the candidates under it.)
- **A message that names another script's fix must match that script's gate.** One
  script said "harvest-cleanup.sh writes the patch" for a case the cleanup skipped.
  Add a case in the named script's tests for the exact state the message describes.
- **A fallback that widens what's trusted needs the case where that's wrong.** "No
  tracking refs: skip what any remote has" would have sent a new, empty remote
  history only a private one held. Ask what the fallback lets through, not only
  what it stops refusing.
- **A reminder keyed to "what this push adds" goes quiet after the first push.** The
  eval warning compared with the commits a push sat on, which the second time is
  the branch's own tip. Compare with where the branch left the base.
- **A warning about "what's new since the last run" needs a base the runs don't
  overwrite.** The scan's list of what landed since an unmarked scan first compared
  with the scan just before, so a third scan dropped what the second had listed,
  and the mark would have counted it reviewed. Keep the first base until the step
  that consumes it.
- **Reusing a report that lists every malformed line or duplicate ID** (as
  `kit-candidates.sh diff` does) for "what's new" lists the old ones again: filter
  them against the base. The same line at two branch tips counts as a duplicate, so
  take the base's unique rows first.
- **A git call for each line of a file nothing prunes** slows forever (11 commits, 300 rounds: 16.7 s a push): draw the history once.
- **`--no-merges` hides a conflict resolved by hand;** `git show --remerge-diff` (git 2.35) shows what isn't git's own. (Both: `review-stamp.sh`, kit#90's audit.)
- **Fixed names in `/tmp`** can be pre-created; use `mktemp` and a `trap` to clean up,
  unless the directory holds something the user may need afterwards (backups, logs a
  report points to): then keep it, print its path, and say why in a comment.
- **A loop over billed or slow runs that ends with a summary stops when one doesn't
  finish, and on Ctrl-C.** (One that writes as it goes, like `mutate.sh`, can exit in
  its trap.)
  A child that handles the signal and exits with a code lets bash start the next
  one. Have the loop's `trap … INT` only set a flag, start no next run once it's set
  or after an exit that means "didn't finish", print the summary of what already ran,
  and exit 130 at the end: an `exit` inside the trap loses that summary, and with it
  what was billed. (`run-evals.sh --unstamped`, found in two review rounds.)
- **A count of "files that matched" is taken from what each printed, not from what
  it didn't.** `run.sh --case` counted every file whose log lacked "no case
  matches", so a file that skipped itself for a missing tool made a mistyped
  pattern exit 0.
- **A reader of a saved log requires what the run prints last.** A run stopped
  partway leaves a log whose every line is a pass: `test-plan-draft.sh` drafted a
  `prove.sh` table cut after two rows, and an `--unstamped` log cut between suites, as
  clean passes (kit#82's audit).
- **A prompt reads stdin.** A command run inside a `while read` loop inherits the
  loop's input; give it `</dev/null` so a prompt fails instead of eating rows.

## 3. State leaking in

- **Environment:** a test run from a hook inherits `GIT_DIR`, `GIT_WORK_TREE`,
  `GIT_INDEX_FILE`, and the user's git config; an exported `KIT_ROOT`, `KIT_SKIP_SCRIPT_TESTS`, or `CI` changes
  what a script does. Clear what the script doesn't own, and print a line when a
  switch narrows or skips a check.
- **A hook's `GIT_DIR` follows its children.** Git sets it for a hook run from a linked
  worktree, so a child that `cd`s into another checkout still reads the pushing
  worktree's index. Clear it for that child only, with the two that travel with it
  (`env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE …`): the hook's own git calls
  may need them. (The pre-push hook's `check.sh` run missed a file dropped from
  the index this way.)
- **Files the script reads by default** (`.forbidden-terms`, `.harvest-sources`,
  `.harvest-state/`, `~/.claude`, the eval stamps and review rounds in the git dir): give tests a
  variable to move them (`FORBIDDEN_TERMS_FILE`, `HARVEST_SOURCES`,
  `HARVEST_STATE_DIR`, `CLAUDE_CONFIG_DIR`, `KIT_EVAL_STAMPS`, `KIT_REVIEW_STAMPS`), and add a case that the real one isn't
  touched.
- **A script that runs something billed or outward-facing gets an override for the
  command itself** (`KIT_EVAL_CLAUDE`), and its tests set it to a stub that records
  its arguments. Then make the tests fail closed without it: run a scratch copy of
  the script (no `node_modules` beside it) on a `PATH` whose first `claude` is the
  stub, so a broken override, or a `prove.sh` break that skips it, still can't reach
  the real one. (`run-evals.test.sh` at first relied on the export alone.)
- **A filter flag you add may combine with the caller's in the tool's own way.**
  `--tag` is repeatable and matches any of the tags, so `-- --tag x` beside the
  script's own tag widened a run it was meant to narrow. Read how the tool combines
  repeats before passing extra flags through, and refuse the ones that undo yours.
- **Don't edit a script while something is still running it.** bash reads a script
  as it goes, so an edit lands in the middle of a run: a loop calling
  `run-evals.sh` died with a syntax error at a line that had just moved. Wait for
  background runs to finish, or run a copy. The baseline counts: `check.sh` started
  in the background on a fresh branch was still in its script tests when the first
  edits landed in the scripts they run. Give it a worktree of its own
  (`scripts/kit-worktree.sh <dir> --detach <start>`), or wait for it. `prove.sh` runs
  the checkout's own `mutate.sh`: editing it mid-run broke the run's last step.
- **A test file can't deliver Ctrl-C to a script that traps it.** `run.sh` starts
  each file in the background, where SIGINT is ignored, and a shell can't trap a
  signal ignored when it started: the trap never runs and the case fails for that
  reason alone. Start the script under test through
  `perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV' <script> …` (`run-evals.test.sh`).
- **The date is an input too.** A script that compares dates gets a test override
  (`HARVEST_TODAY`), checks its format, and says when it's in use. A case that relies
  on the real date passes today and fails later (one expected "due" for a date that
  was still five days off).
- **The user's git config reaches `git grep` and `git diff` too** (`grep.patternType`,
  `grep.lineNumber`, a diff prefix): when their output is hashed or parsed, pass the
  flags that pin it (`-G`, `--no-color`, `-c grep.lineNumber=false`). A path after `--` is read from the directory git runs in, and `:(top)` is a file's name under `GIT_LITERAL_PATHSPECS`: run git at the top (`git -C "$top"`) with plain paths (`review-stamp.sh --unread` printed nothing, exit 0, both ways).
- **Git ref names:** `%(refname:short)` prints a remote's HEAD symref as just `origin`.
  Use `%(refname)` and skip `refs/remotes/*/HEAD`. `git ls-remote --heads origin
  <name>` matches a ref's last parts, so `fixes` finds `refs/heads/team/fixes`: ask
  for `refs/heads/<name>` (`kit-worktree.sh`, kit#78's audit).
- **A command a hook or message hands on reads the state it will run in, not the
  hook's.** The pre-push warning named only `run-evals.sh --unstamped`, which reads
  the checkout's working tree, so a push of another branch got a command that found
  nothing to run, while each suite's own command would bill, and stamp, the other
  checkout's content. Print what the hook knows
  (each suite's command), and say where to run them (kit#78's audit).

## 4. Test fixtures

- **Fixtures sit beside the checks.** A home-directory path in a fixture trips the
  machine-path check, and a test term that the copy-based `check.sh` cases scan for
  trips the forbidden-terms scan. Build such strings from pieces
  (`"/Us""ers/…"`, `term="zeta""quux"`).
- **A refusal the tool would also make needs `tn` on the tool's message.** With the
  script's own check removed, git still refused a start that names no commit, and
  the case passed on exit 2 (`kit-worktree.sh`, a prove.sh survivor).
- **A case must be able to fail on the behavior it names.** A pattern like `'alpha .*'`
  matches the header line and proves nothing. Match the specific output.
- **A case built on an edit that changed nothing proves nothing.** Check the edit took
  effect (`check.test.sh`'s `edit` helper does).
- **"The first matching file" may belong to another run.** Directories a script keeps
  pile up; read the path the run itself printed.
- **A case function's exit code is its last command's.** A helper that ends with
  `cat "$log"` or `echo` reports 0 whatever the script did. Keep the command whose
  exit you're testing last, or capture its code.
- **A case that reads the real repo's files changes when they do.** The copy-based
  `check.sh` cases include every tracked file, so a case about plan files failed the
  day a real plan row matched. Give the case a file of its own.
- **A stub's leftovers aren't the tool's.** `run-evals.sh` removed the stub's scratch
  directories and failed on the real CLI's, which are write-protected with a sealed
  part (mode 000). When a script cleans up after a tool, run it once for real, look
  at what the tool leaves (`ls -la`), and build the fixture to match.
- **Cases encode a design, not just a bug.** When review changes the design, rewrite
  the cases rather than adjusting them to pass.

## 5. Prove the cases can fail

Write a spec for `scripts/tests/prove.sh`: one break per line, four TAB-separated
fields (file, exact old text, new text, test command) and an optional fifth (a match
number, when the old text repeats), paths from the repo root:

```
scripts/harvest-scan.sh	if [ "$n" -ge "$bar" ]; then	if [ "$n" -gt "$bar" ]; then	scripts/tests/run.sh harvest-scan
```

The test command can be narrowed to the cases about the rule a break touches:
`scripts/tests/run.sh check --case '*budget*'` runs only the cases whose whole name
matches the pattern, in `check.test.sh` (a file named exactly that is the only one
run; a part of a name takes every file that has it). Without it each break
over `check.test.sh` takes about two minutes. A pattern no case matches exits 2, so
the unbroken run can't pass with nothing run. Two limits: a case named only "…and
the push goes ahead" isn't taken by its topic's pattern, so put the topic word in
the name of each case a break should reach; and a skipped case's command never runs,
so a case that relies on what an earlier one left behind fails under a filter (the
unbroken run shows it: widen the pattern).

Then run `scripts/tests/prove.sh <spec>`. It copies the repo to a scratch directory,
runs each test command once unbroken (it must pass), and applies, runs, and restores
each break there with `mutate.sh`. A break whose old text isn't in the file stops the
run before anything changes: a hand-written `sed` loop would let it do nothing and
"pass". Break each behavior the change claims, plus each review finding you fixed.
Every row must say `killed`:

- `SURVIVED`: no case noticed the break. Add one.
- `killed?`: the log shows the code didn't parse or load (an unbalanced quote, a
  syntax error), so no case may have run. Rewrite the break so the script still runs.
- `timed out`: noticed, but only by a hang until the time limit: add a case that fails
  on it outright.

The table's Log column points at logs prove.sh keeps (outside the copy); read one
before trusting a kill, then delete the log directory. Put the table in the PR's test
plan: `scripts/test-plan-draft.sh --prove <log>` (a log saved with `2>&1`) gives it without the Log column's
local paths.

## When review finds a new trap

Add it to the matching section above, in one line with the case that showed it, in the
same branch as the fix.
