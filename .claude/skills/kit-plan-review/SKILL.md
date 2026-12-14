---
name: kit-plan-review
description: Checklist for writing or changing a multi-PR plan in this repo (docs/plans/), built from what reviews of the kit's own plans kept finding. Covers steps that can't run as written, a step ordered before what it needs, a rule changed in one file while others repeat it, commands only the user can run, and keeping the plan's status, order table, and Progress log in step. Use before writing a plan, before /code-review on a branch that adds or reorders plan steps, when a step turns out not to work as written, and when ticking a step off.
---

A plan here is instructions for a later session that has none of this one's context.
Reviews of the plans kept finding the same faults, and each one cost a round. Go
through the list **while writing**, then again before the PR. CLAUDE.md's **Before
opening a PR** still applies in full: a plan PR is "wording only" for the trial run,
and nothing else.

## 1. Can each step run as written?

- **Try the command the step names.** A step that says "extend the script to run X"
  is checked against what the script does today (its header, its `usage`). One step
  told an eval suite to load a sibling plugin; the tool refuses anything outside the
  directory it runs against, and only an experiment showed it.
- **A command only the user can run is marked as theirs.** Try it headless
  first: a plan step waited on the user for `/context` and `/skill-doctor`, and
  `claude -p "<either>" </dev/null` prints its table at no cost (2.1.332; the gate's G7
  has the whole command. `/doctor` is unverified). Check for a
  CLI form too: `claude plugin …` does from a shell what `/plugin` does, and
  `claude --plugin-dir <dir> plugin details <name>` gives a plugin's listing cost
  without `/context`.
  If neither works, write "the user runs … and passes on …", and say what the step does with the
  answer. Anything in a consuming repo is the user's call too: say "with the user's
  go-ahead".
- **A step that needs a number says where the number comes from**, in which repo,
  on which model. "Record the listing size" was unanswerable until the plan named
  one reference repo for before and after.
- **Say what the step leaves for a later one.** If a step can't finish something
  because its other half doesn't exist yet (a skill section a later step adds),
  write it under the step's result *and* in the later step.

## 2. Is the order right?

- **For each step, list what it reads or relies on, and check each is built by an
  earlier row.** A step that rewrites text about where something lives goes after
  the step that moves it. A step graded by an eval case goes after the suite exists.
- **Phases group by kind; the order table is the order.** If the two differ, the
  plan's first lines say which to follow, and the status line names the next step.
  A session once picked the first unticked checkbox instead.
- **A rule that takes effect before its tooling exists says so where the rule is
  stated**, not only in the plan ("until steps X and Y land, stop at the proposal").
  Then read every other sentence in that file that tells the reader to go ahead:
  the gate said "stop at the proposal" in one section and "yes: build it" in the
  next.

## 3. Does a change name every place that repeats it?

- **Search before writing the step:** `git grep -n '<the term>'` across the repo,
  and list every file in the step itself: skills, the files next to them, script
  headers, CLAUDE.md, the README, the kit's own profile, the eval fixtures, tests.
  A step that says "and everything that repeats it" gets the list written out.
- **Name the one copy.** When several files state a format or a rule, the step says
  which file owns it and that the rest point there.
- **Check what the scripts already assume.** A format the source repos' existing
  lines don't follow can't be enforced by a parser without stranding those lines:
  look at real data (forms and counts only, never copied here) before a step says
  "validate".

## 4. Is the plan in step with itself?

When a step lands, the same PR changes all of these:

- the step's checkbox, and a **Result** under it saying what was actually built
  where that differs from the step's text
- its row in the order table (state, and "next" on the row after)
- the status line at the top ("Next: step …")
- the Progress log row, **at the end of the table** (rows are in PR order; one was
  once inserted above an earlier PR's), with `kit#?` until the PR is open and its number in a
  follow-up commit (`check.sh` warns locally and fails on GitHub Actions)
- any decision the step settled, in the Decisions section
- where the plan says the user approves a step before it's built, the Result says
  they did, and when (step 3.5's first Result left it out)
- the profile's **Plan → Source of work** line, if the active plan changed
- when a PR does part of a step ahead of the step's own order, or isn't one of the
  PRs the step lists, the step's text and its order row say so, not only the
  Progress log (kit#74: a harvest merged while step 5.4 still said it waits)

And always:

- **No consuming-repo names**, here or in the PR. Say "a consuming repo", "the
  reference repo from step 0.2". The mapping lives in personal memory.
- **One step per PR** unless the plan says steps may share one; say in the order
  table when they did, and why.
- **Version levels are decided in the step**, against CLAUDE.md's **Releasing**
  list, with the reason in the Result. Don't leave "decide in review" standing
  after the review.

## When review finds a new fault

Add it to the matching section above, in one line with the plan step that showed it,
in the same branch as the fix.
