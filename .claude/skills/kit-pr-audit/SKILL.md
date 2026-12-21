---
name: kit-pr-audit
description: This repo's checks on top of kit-dev:audit-pr for auditing a kit PR. They re-derive its test plan (the eval stamps, the forbidden-terms scan, review rounds matched to the final commit) and set the order for fixing one without spending twice. Use with kit-dev:audit-pr when asked to "audit this PR", "audit kit#N", "double-check that PR before I merge", or to check another session's PR here.
---

A PR here arrives with a test plan written by the session that did the work.
`/code-review` reads the diff; this reads the **claims**: each line of the test plan,
and each fact the diff states, is run again from a clean copy by a session with none
of the author's context. The first audit (kit#72) found no bug in the diff's code. It
found a false sentence in the last commit, added after the last review round, and a
plan that leaned on a split only the PR body defined.

**Load `kit-dev:audit-pr` first** (enabled here from `main`; for a PR that changes
it, or while the installed kit-dev is older than 1.17.0, read `plugins/kit-dev/skills/audit-pr/SKILL.md`
from the PR's head instead, `git fetch origin pull/<n>/head` then `git show FETCH_HEAD:<path>`,
and its `report-form.md` and `lenses.md` the same way where it says to open them). It holds the workflow:
the worktree, the lenses, confirming a finding, the report's form, fixing, and
cleanup, with this repo's facts in the profile's **Audit** section. This skill adds
what a kit PR claims and how an audit here fixes and spends: sections 2 to 5 below
are `audit-pr`'s sections 4 and 5 for a kit PR, section 6 here is its section 7 (the
report), section 7 its section 9 (cleanup), and the fix section replaces its section
8, except for section 8's checks before the worktree (the branch hasn't moved, not a
fork), which the fix section's step 1 runs. Where the two differ, this one wins in this repo.

Three rules hold throughout:

- **The PR is read-only until the user has answered section 6's decisions.** No
  push, no comment, no edit before that. Findings go to the user. `/code-review` stays at the level CLAUDE.md gives,
  never `max` or `ultra` unless the user asks.
- **The audit spends nothing on evals or trial runs.** A case worth measuring, or
  a claim only a model run can check (section 3's "run the thing" doesn't cover
  those), goes on section 6's list with its cost, and runs only after the user
  answers. Saying "fix" doesn't lift this for a run the list didn't name.
- **Never work in another session's checkout.** `git worktree list` shows them; the
  author's may have uncommitted work, and the main checkout may be in use too. Use
  a worktree of your own in this session's scratchpad directory (`<scratch>` below).

## 1. Get the PR without touching anyone's checkout

`kit-dev:audit-pr` section 1, with `origin` as the remote; set the worktree up as the
profile's **Run → Worktree setup** line says. `<head>` and `<base>` below are the ones
it names, and `<owner/name>` is `rdandrow/agent-skills-kit`. An earlier audit's report here is
a comment headed "Audit report", or, before kit#80, the body's part with that heading:
read either now, as `audit-pr` section 1 says, and the rest in section 2
below, after `audit-pr` sections 2 and 3.

## 2. List the claims

One line each, with how it will be checked:

- every sentence of the test plan that says something was run, passed, agreed, or
  was covered
- every sentence the diff adds to a file agents follow (a skill, CLAUDE.md, the
  profile, the plan) that states a fact about a script or a tool: "X fails without
  Y", "Z reads the file from W"

## 3. Check each one again

Start with `scripts/audit-claims.sh <n>`, from the worktree: in seconds it runs the
rows marked **script** the same way every time, and exits 1 when one needs a look.
Run it here, not at section 1: it marks each commit by whether the body mentions it,
which is the author's claim. A line it prints is a lead: open what a ✘ points to.
When `<head>` lacks the script, or the diff touches it, `scan-terms.sh`, or
`lib/eval-stamp.sh`, run the copy in a worktree at `<base>` (`scripts/kit-worktree.sh
<scratch>/wt-<n>-base --detach <base>`, which also runs `npm ci` there; kept for fix step 1's measuring; the script reads the PR
from git and GitHub, not its own files): a PR isn't checked by the copy it edits. Run
the head's instead when `<base>` has none, and beside it when the diff changes how
`lib/eval-stamp.sh` makes ids (the base's misses new stamps); say which copy said what.

| The PR says | Check |
|---|---|
| `check.sh` passes | Run it in the worktree, in the background (it takes minutes). It also covers versions, changelog entries, and budgets |
| CI is green | **script:** `Kit checks` passed on the checks GitHub holds for `<head>` |
| No consuming repo is named | **script:** `scripts/scan-terms.sh` on the diff, the body, the title and branch name, and every commit's message, identities, and added lines (a name one commit adds and a later one removes is still published) |
| The evals passed and are stamped | **script:** each suite is unchanged since the branch left its base, stamped for `<head>`, or has no stamp. Stamps exist only in the clone that ran the evals: for a PR built on another machine, say it can't be checked here. A bump of the pinned CLI needs every suite whatever it prints (the profile's **Dependencies** section) |
| "Checked against the tool" | Run the comparison again and widen it: inputs the author didn't list, and the **value** the tool returns, not only whether it accepts the input (Ruby parses `true` and `~`, as something other than text) |
| A suite isn't stamped, or a case failed | Read the kept trace (`failed-traces/` in the run's results directory, if it's on this machine), and list the case for measuring in section 6's decisions: a three-run suite hides a case that fails half its runs (kit#74's passed three of three, then 12 of 20) |
| The diff adds a "read this file" pointer to a step that has one | List the older pointer's case for measuring too: on kit#74 the new pointer, placed first, took it from 17 of 20 to 10 |
| prove.sh killed every break | Each new case has a break in the table, and every row says `killed` (prove.sh exits 0 with a `timed out` or `killed?` row too). Run one again only when a case looks unable to fail: each costs about two minutes over a whole test file, and seconds with the break's cases named (`scripts/tests/run.sh <file> --case '<glob>'`) |
| A changelog entry | It names everything in the diff that changes what a consuming repo's agent reads |
| The sentences changed after the trial | `git diff <the commit the trial ran on> <head>` on each skill it ran: every changed sentence that alters what the trialled request does is on the body's list (kit#75's left out two) |
| A script reads another run's log | Feed it real logs cut off partway (kit#82's drafted two as clean passes) |
| A review finding was fixed | Pick the ones that changed behavior and check the fix is in `<head>`, then try it on the finding's other forms (kit#77's fixed doubled slashes in absolute `--touch` paths only; a relative one was still called free) |
| An eval case stands in for the trial run | Read the case's fixture and graders against `<base>`'s skill: if they pass there too, the case doesn't show the change (kit#85's fixture already asked for the new behavior). The trial is still owed (CLAUDE.md step 3 names nothing that replaces it). To prove the case, one narrowed run on a copy of the plugin with `<head>`'s case and `<base>`'s skill text, on section 6's list |
| A fact the diff states | Put the repo in the state the sentence describes and run the thing. (kit#72's profile said `check.sh` fails in a worktree without a copied `.forbidden-terms`; it passed) |

## 4. Which commits did each review cover?

The script's commit list (`git log --format='%h %ci %s' <base>..<head>`, each
marked by whether the body mentions its hash), beside the test plan's review rounds,
consistency check, trial run, and eval runs. For each, find the commit it ended at.
Every commit after it is uncovered: list what it touches. A script change or a new
fact in an uncovered commit is a finding by itself; for the review rounds alone, one the body
lists as read by no round after three rounds, or fixes changing no code and no rule, read it instead. The rules these rest on: CLAUDE.md's **Before opening a PR** puts the
consistency check after the review, on the diff with its fixes; `kit-skill-review`
puts the trial run after the last change to behavior, unless the PR says which
sentences came later. The commit that fixes a round's findings is covered only when a
later round read it (`kit-dev:work-step` step 6): if none did, say so, and whether it changes a script.

## 5. The plan and the body tell one story

When the diff touches `docs/plans/`, go through `kit-plan-review` section 4, then:

- Numbers stated twice agree: counts, rounds, versions, file names, in the plan,
  the changelogs, and the body.
- Nothing a later session needs is in the body alone. A split into several PRs, a
  decision, or what a later PR will hold belongs in the plan: the body isn't reread.
- No line of the body is stale (a warning it says is outstanding that a later
  commit cleared, "all stamped" above a paragraph that says one isn't).

## 6. Report, then stop

In the form `audit-pr` section 7 points to (its `report-form.md`, opened with Read at that skill's
base directory, or from the PR's head when the opening says so), with these severities in place of its own.

- **High:** merging would send something wrong to consuming repos, publish a name,
  or a required check didn't really pass.
- **Medium:** a false sentence in a file agents follow, a required step not done on
  the final commit, a plan a later session can't follow.
- **Low:** a gap nothing realistic reaches, wording, numbers that disagree.

Verify each finding yourself before it goes in the report: a sub-agent's is a lead.

**End with one list of decisions**, so the user decides once what is fixed and
what is spent: every finding with "fix", "leave", or "follow-up PR" proposed;
what the fixes cost in suites, from section 3's copy with `--touch <each file a fix
would edit, from the repo root>`: it goes by the file, not the kind of fix, and one reworded
sentence in a skill costs its plugin's suite (kit#77's list called two such fixes
wording and named no run, which cost a second stop); each case to
measure and its cost, with about $4 more for a case that fails after the fixes;
any other run the fixing may start (an unstamped suite of a plugin the fixes won't
touch; a suspected cause tried on a scratch copy, about $2 a try);
whether a suite that fails only on a case no worse than on `<head>` and `<base>`
gets one more run; and the push, the report's comment, and any sentence
of the author's body a fix corrects, named in full. Listing those saves a stop to discuss them.
The fix section's steps 5 and 6 say how the push and each post are approved when
they run: tell the user which of them will stop at a prompt. Then stop. Fixing is
the user's call, and so is anything the list didn't name.

**The report goes on the PR unless the user says not to** (`audit-pr` section 7 owns this rule;
the fix section's steps 5 and 6 say how each post is approved here): the list says so. With no
fix to push (every finding left or a follow-up PR), post it as the fix section's step 6 says
once they answer and any run they approved has finished, with the `Kit checks` run on `<head>`:
if it hadn't finished, write it as pending and post step 6's second comment once it has. If the
fixing stops before its push (step 1's checks, a refused push), post it then, with why it
stopped.

## 7. Clean up what you made

`git worktree remove --force <scratch>/wt-<n>`, and the same for a base worktree
section 3 had you add and any the fix section below did, then `git branch -D audit-<n>-fixes` once it's
pushed; and the plain directories your own runs left in the scratchpad or the temp
root (a scratch copy of a plugin, an eval's `e-` directories once no eval is
running). Nothing else: no `git worktree prune`, which also drops other sessions'
entries, and no other worktree or branch, stale or not. In your last message, say
what you removed.

## If the user says to fix the findings

Kit#74's fixes took two hours: edits went in three waves, each one cost the stamps, and the
suites were run between them. The order below does each thing once. The fix commits still get
CLAUDE.md's **Before opening a PR** in full; this says when, and what they'd record in the test
plan goes in the report's comment (step 6).

1. **Worktrees of your own.** The PR's branch is usually checked out in the author's
   worktree, and git won't check it out twice:
   `git worktree add --no-track -b audit-<n>-fixes <scratch>/wt-<n>-fixes <head>`
   (`scripts/kit-worktree.sh <scratch>/wt-<n>-fixes audit-<n>-fixes <head>` also runs `npm ci`)
   for the edits, after `audit-pr` section 8's checks (`git fetch origin`; stop if
   `origin/<headRefName>` isn't `<head>` or the PR is from a fork) (the one branch an audit makes: if the name is taken, another
   session is fixing this PR, so stop and tell the user). Eval runs that must not have an edit land under them use section
   1's worktree, which is at `<head>` (the head worktree, below) and, when a case is
   to be measured, `git worktree add --detach <scratch>/wt-<n>-base <base>` (unless
   section 3 added it). Set each up as the profile's **Run → Worktree setup** line
   says, or the runs use another CLI.
2. **Measure before editing.** Each case on the list:
   `scripts/run-evals.sh <plugin> -- --case '<case>' --runs 20` (the banner still
   says 3 runs; about $2 a case; a narrowed run leaves no stamp), in the base
   worktree and the head one. A case the PR adds has no run on `<base>`: compare
   with a scratch copy of the plugin without the change it tests. Start the arms
   together, each with its own `KIT_EVAL_OUT`: each then warns that the others'
   scratch directories remain and prints a command to delete them. Don't run it
   while any arm is going (run-evals removes its own; tried with two suites, both
   stamped). Three or four at once at most: a run that failed on an error, not a
   grader, is load, and is run again (not tried further than two). Equal rates mean
   the PR didn't cause it; a worse head is a finding. Read the failed traces for
   what the failing runs share before blaming the judge or the case: on kit#72 all
   five had skipped the same instruction. Try a suspected cause on a scratch copy
   of the plugin (`scripts/run-evals.sh <copy> -- …`) before it goes in the branch.
   Only runs the decisions named: ask before any other. A suite whose plugin the
   fixes won't touch can start now, in the head worktree
   (its stamp is for content the fixes leave as it is); the cross-plugin suite only
   if no fix touches a description or the root `evals/`.
3. **Map, every edit, then the review.** Load the checklists. Then, before the first
   edit, do CLAUDE.md's "map it", with the topics the fixes change given to the
   `kit-consistency-checker` agent with no diff (here for any fix to a rule,
   crossing plugins or not): open each place it lists, and change the ones that
   state the rule in the same commit. On kit#77 a fix to one fix step contradicted
   the step before it, and only the review found it. Make all
   the fixes, with cases and `prove.sh` for a script change; check each command a
   fix adds against the tool (CLAUDE.md step 2). For a changed script, run
   `scripts/tests/run.sh <its name>` and `shellcheck` on it before any full check:
   kit#77's first full run failed on a lint line after five minutes. Commit. Then `/code-review` on the
   whole diff from `<base>`, given as CLAUDE.md step 4 says for a branch in another worktree (not from `<head>`, as `audit-pr` has it: here the
   author's text is in scope), with `scripts/check.sh` beside it once any suite step 2 started has ended. Verify what it finds. Fix what is
   in the audit's own commits and anything important, then review those fix commits as `kit-dev:work-step` step 6 says (three rounds at most; the report lists a commit no round read); a nit in the author's text
   goes on a list for the user unless the decisions said to fix those too. Then the
   `kit-consistency-checker` agent, on the diff with those fixes, as CLAUDE.md
   orders the two (section 4 counts a commit after it as uncovered); fix what holds.
   A finding of a kind section 3's table doesn't check gets a row there.
   Trial a changed behavior once, after its last edit; a change the trial forces
   gets `/code-review` on that commit. A fault of a kind the
   checklists don't list goes into the matching one (`kit-skill-review`,
   `kit-script-review`, `kit-plan-review`).
4. **Freeze, then check and run.** No edit under `plugins/` or the root `evals/`
   after this. In the fixes worktree, on its last commit: `scripts/check.sh` first,
   alone (its script tests read the same scratch root the evals write to; not again
   if step 3 ran it on this commit), then each suite whose content changed
   (CLAUDE.md's **Releasing** says which), started together like step 2's arms
   (`scripts/run-evals.sh --unstamped --dry-run` lists them when the PR's base is
   `main`; without `--dry-run` it runs them in turn, slower). An eval case that
   fails isn't run again in the hope of green. Measure it on the frozen commit against `<head>`: step 2's numbers are
   from before the fixes, and stale for any case whose skill a fix edited. If it's
   no worse than `<head>` and `<base>`, say so with the odds (a case failing one run
   in ten fails a three-run suite about one time in four), and run the suite once
   more only if the decisions said to.
5. **Before the push, read the settings: they decide what the go-ahead is**
   (`kit-dev:work-step` step 7 owns this rule and lists the files). **Without an ask
   rule for `git push`, ask in chat and wait** (step 6 says how the comment is approved). With one, the
   prompt is where the user approves. The decisions said a push was coming; they
   aren't the go-ahead. Either way, first say what goes where
   (`git push origin audit-<n>-fixes:<headRefName>`), that the author's worktree
   will be behind the remote, and what is still open: an important finding left, a
   suite still unstamped, a cost past what was named. Then run it in that form. A
   refused call is a no: never reword the command around the rule. If one ran with
   no prompt where a rule should have asked, stop and say so.
6. **The report goes on the PR as a comment right after the push, never into the body** (the
   user's rule, 2026-12-16: the body is the author's test plan). No ask rule covers `gh pr
   comment`: the answer to section 6's decisions approved it, unless it said not to post
   (`audit-pr` section 7). Don't hold it for CI: kit#76's sat drafted through the wait, and a
   session that ends there leaves fixes on the PR with nothing to say what they were. If the
   decisions named a false sentence in the author's body, correct it first, and only it (this repo's one exception to `audit-pr`'s "no body edit ever"): start
   from the body the PR has now (`gh pr view <n> --repo <owner/name> --json body -q .body >
   <file>`), scan the file, say what changes, then `gh pr edit <n> --repo <owner/name>
   --body-file <file>` (an ask rule prompts for it). The hook refuses that for a body that was
   never a test plan: put the correction in the comment. Write the report to a file, under a
   heading `## Audit report: <branch> at <short sha> (<date>)`, in section 6's form: what the audit found, how each
   finding was resolved (the table's `fixed <short sha>`), any fix commit no round read, every measurement, the suites' final state, and `Kit checks` on that
   commit (its run if it has finished, because nothing was pushed and CI was done; otherwise
   "pending on `<sha>`"). Scan the file with `scripts/scan-terms.sh`, then `gh pr comment <n>
   --repo <owner/name> --body-file <file>`, in a command of its own. If it said pending, wait
   for `Kit checks` on the pushed commit (on `<head>`, when nothing was pushed)
   (`kit-ci:watch-pr-ci`'s approach, without its body edit) and post a second short comment
   headed "Audit report: CI", with the run, its commit, and any commit pushed since.
7. Section 7's cleanup (the base and head worktrees and any scratch copy too), and
   tell the user what is still open.
