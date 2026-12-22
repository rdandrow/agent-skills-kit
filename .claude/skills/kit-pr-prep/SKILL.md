---
name: kit-pr-prep
description: The order to run CLAUDE.md's "Before opening a PR" in for a kit branch, so each check runs once and nothing reads a tree that's being edited. Covers the baseline in its own worktree, what to prepare while it runs, the review rounds, the consistency check, the eval runs on a frozen tree, and the PR body's required parts. Use when starting a kit branch (its first section), and when its work is written and it's time to "get this ready for a PR", "run the pre-PR steps", or "open the PR".
---

CLAUDE.md's **Before opening a PR** owns the rules: what each step is, and why. This
is only the order to do them in, worked out by hand on several branches before it was
written down. An audit of someone else's PR follows `kit-pr-audit`, which has its
own fix order for a branch that already has a PR and a test plan to re-check.

**One rule runs through all of it: don't edit a tree something is reading.** A
baseline, a full `scripts/check.sh`, a `/code-review`, and an eval run each read the
working tree while they go. Either wait for them, or give them a tree of their own.
`$SCRATCH` below is CLAUDE.md's.

## 1. When the branch starts

1. **The branch's worktree:** `scripts/kit-worktree.sh "$SCRATCH/wt-<slug>" <branch>`.
   Not the main checkout: another session may be using it.
2. **The baseline, in a second worktree, in the background:**
   `scripts/kit-worktree.sh "$SCRATCH/wt-<slug>-base" --detach origin/main`, then
   `scripts/check.sh` there. Editing can start at once, since nothing reads the
   branch's tree. Keep this worktree: later steps run eval copies and measurements
   from it.
3. **Load the checklist** for what changes (`kit-skill-review`, `kit-script-review`,
   `kit-plan-review`) and map every place that states what you're changing
   (CLAUDE.md, "Before writing: map it").
4. **Tell the user what the billed parts will cost** before the first one: trial
   runs, each suite the branch will change (about a quarter a case), a case measured
   at 20 runs. Past estimates were low by half when measurements were left out.

## 2. While writing

- Each commit goes through the pre-commit hook (`scripts/check.sh --fast`). The
  first commit under `plugins/<plugin>/` carries that plugin's version bump and
  changelog entry.
- **For a script:** one case per behavior, and a line in the prove.sh spec for each
  as you write it (in `$SCRATCH`, not the tree), its test command narrowed with
  `--case` where the file is long. Put the topic's word in each case's name, or the
  pattern won't take it.
- **For each command or tool behavior the branch states,** check it against the tool
  now and note what confirmed it: that list is the PR's "Checked against the tool".
- **A trial run** (CLAUDE.md step 3) comes after the last change to what a skill
  does, from a throwaway directory.

## 3. First freeze: check, prove, review

Commit everything, then start these and make no edit until all are back. Save each
script's whole output to a log (the check, prove.sh) in `$SCRATCH` (`> "$SCRATCH/<run>.log" 2>&1`): section 6
drafts the test plan from those logs.

- `scripts/check.sh` in the branch's worktree, in the background.
- `scripts/tests/prove.sh <spec>` for a script branch. It works on a copy, so it can
  run beside the others; split a spec that would take over ten minutes.
- `/code-review` at the level CLAUDE.md step 4 gives. From a session started in the
  branch's worktree: `<level> origin/main...HEAD`. From any other checkout:
  `<level> origin/main...<branch>` and nothing after it (a path becomes the
  review's target), with that checkout clean.

**When the review returns, record it:** `scripts/review-stamp.sh --record <level>
<the range it was given>`, in the branch's worktree, before any fix. The record is
what section 6 lists the rounds from; a round that isn't recorded reads as none.

Then verify each finding yourself. A prove.sh survivor is a missing case, or a
refusal the tool makes anyway: that one needs `tn` on the tool's message. A `timed
out` row is a case that catches the break only by hanging: add one that fails
outright (`kit-script-review` section 5). prove.sh runs the checkout's own
`mutate.sh`: don't edit it while prove.sh runs.

## 4. Fixes, the later rounds, the other skills

1. Fix confirmed findings in follow-up commits, each fix with its case and its
   prove.sh line, and with its line in the checklist that didn't list the fault
   (point 4), so the next round reads that too. A rejected finding gets its reason, for the PR.
2. **Review the fix commits, corrections too,** at the same level, from the last
   commit a round read: `<that commit>...<branch>`. Repeat until a round's fixes
   change no code and no rule (in this repo, a checklist line beside a fix isn't one), or three rounds have run; the body then lists each
   commit no round read (`kit-dev:work-step` step 6 owns the rule). Record each
   round as it returns (section 3).
   On one script branch the second round found as many faults as the first, two of
   them in the first round's fixes, and ten audits of eleven found a commit no round
   had read.
3. **Then the consistency check,** so it covers the fixes too: save
   `git diff origin/main...HEAD` (run in the branch's worktree) to `$SCRATCH` and hand it to the
   `kit-consistency-checker` agent with the topics the branch changes and the
   worktree's path. Open each line it cites before changing anything.
4. Each fault a checklist didn't list goes into that checklist, in this branch: a
   review finding's line in its fix commit (point 1), where a round reads it. The
   consistency check's fixes, and their checklist lines, come after the last round:
   each such commit goes on the body's list of commits no round read, with what it touches.
5. **If a fix changed what a skill does,** run the trial again (section 2's last
   point): the PR's Trial run is of the branch as it will merge, or says which
   sentences came later.

## 5. Second freeze: evals and the last check

No edit under `plugins/` or the root `evals/` after this, or a stamp is lost.

1. `scripts/check.sh` on the last commit first, alone: its script tests and an eval
   run use the same temp roots (`kit-pr-audit`'s fix order says the same). Save its
   output to a new log, as section 3 says: this run, not the first freeze's, is the
   one the body records.
2. `scripts/run-evals.sh --unstamped --dry-run` lists the suites the branch changed.
   Run it without `--dry-run`, in the branch's worktree (a stamp is for that tree's
   content), with its output saved to a log: it runs them in turn. A changed `description` brings the cross-plugin
   suite in by itself.
3. **A case that fails:** read its trace in `failed-traces/` before anything else,
   and never run again for green (CLAUDE.md, **Releasing**). A new case is proved
   on a copy, run from the base worktree: a guardrail case on one whose rule says the
   opposite, a supporting-file case on one where nothing points to the file
   (CLAUDE.md, **Releasing**, says what each result means).

## 6. The body, the push, the PR

1. **Write the body to a file in `$SCRATCH`** from the logs. Start from
   `scripts/test-plan-draft.sh --check <log> --prove <log> --evals <log> --reviews <log>` (each flag
   for each log, in the order the body gives them; the last is `scripts/review-stamp.sh
   --list > <log> 2>&1`, run in the branch's worktree once the last commit is made, with
   the parent branch as its argument for a stacked PR): it prints the check's result,
   case count, and warnings, prove.sh's counts and table, each suite's line,
   failing cases, and total, and each recorded review round with each commit no round
   read, so no number is copied by hand, and it exits 1 when a
   log shows something that didn't pass. Then add what no log holds: which commit
   each run was on, "Checked against the tool", "Trial run" (or why none), what each
   `/code-review` round found (the line that names it written "/code-review <level>": the hook looks for that) and every finding's
   resolution, the "other-skills search", and for a plan step its row. The hook refuses a body without the four parts CLAUDE.md step 7 names.
2. `scripts/scan-terms.sh <body file>`, and the title piped to `scripts/scan-terms.sh -`.
3. Say what the push does, then push, then `gh pr create` with `--repo` and
   `--body-file` (this repo has the ask rules, so Claude Code's prompt is the
   go-ahead for both).
4. **A plan step:** put the PR's number in the Progress log row, commit, push. That
   commit comes after the saved list: the body says so beside its count.
5. Watch `Kit checks` for the pushed SHA in the background (`kit-ci:watch-pr-ci`),
   then record each job's result in the body, a job that didn't run named as that (CLAUDE.md step 8),
   starting from the body the PR has now. **Once CI has finished, run
   `scripts/audit-claims.sh <pr>`** from the branch's worktree and fix what it marks
   ✘ before calling the PR ready: it is the audit's first step, run on your own PR
   (before CI finishes it marks a pending check ✘, with nothing to fix). A job
   cancelled in the queue stays ✘ until it's rerun to a pass (once
   `kit-ci:watch-pr-ci` step 2 shows it got no runner, its step 4 allows one rerun on your own PR without a go-ahead): the body names it meanwhile,
   and the PR can be called ready with that ✘ named. A `·` line is a lead, not
   a fault: the commit that names the PR in a plan reads "NOT mentioned".
6. Remove prove.sh's log directories and the base worktree. The branch's worktree
   stays until the PR merges. Never merge.
