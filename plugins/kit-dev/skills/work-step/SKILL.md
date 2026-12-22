---
name: work-step
description: Fix a bug in how the app behaves, build a feature, or do the next roadmap or build-order item, end to end (branch, green baseline, test-first, /code-review, commit, PR). Use when asked to "fix this bug", "X is wrong, can you fix it?", "add X", "do the next step", or "continue the roadmap/build". Load it before looking for the cause.
---

Read `.claude/project-profile.md` first. You need **Plan** (where the work comes from), **Test**
(the baseline command), **Branching** (base branch, names, PR body), and, for an item that touches a
service such as a database or builds an image, **Run**; for one that changes a published format,
**Stack**. If the profile names a **Conventions skill**, load it too: it holds decisions that are
already made. If the profile is missing, use the `project-profile` skill or ask.

Rules that apply throughout:

- Product decisions belong to the user. If the item needs one (copy, naming, who can see what, a
  budget to relax), ask before writing code, or leave a clearly marked placeholder and list it in
  the PR. The interaction model is one too: modal tools or direct manipulation, what's selected
  after creating something, what survives when the inputs change. Confirm it before building,
  against the reference app the user names if there is one, and record the conventions chosen in the
  skill the profile's **Conventions skill** line names (`CLAUDE.md` if "n/a"). In one repo, a
  feature built on guessed interactions was reworked once the owner compared it with their app.
- So do facts nobody has confirmed (measurements off an approximate drawing, prices, a
  business name): empty or marked as placeholders, never guessed, each listed under the
  PR's "Left for the user" (step 7's PR body), your reading of the source in the PR as a
  reference. Measure options against a limit (a page count, a budget) before offering them.
- Tooling may be newer than your training data. Check `--help` and the official docs
  instead of relying on flags you remember. The same goes for how a library behaves
  (event propagation, rendering flags, how a rate limiter keys requests): before a
  fix depends on it, read the installed source (`node_modules`, `vendor`, the
  framework's own classes). In one repo, three guesses about a canvas library were
  each wrong or unverified, and one grep of its source settled each.
- Actions outside the local checkout need the user's OK every time. That means
  creating or deleting hosted repos, changing repo settings or branch rules, domains,
  hosting or deploy accounts, and anything that bills. Pushing and PRs are covered in
  step 7. Local branches and commits don't need this.

## 1. Pick the item

- Open the profile's **Source of work** and apply its **Picking the next item** rule,
  unless the user named an item.
- Check `git log --oneline -15` and `gh pr list --state all --limit 10`. An open PR may
  already cover the item. If it depends on an unmerged branch, branch from that one and
  say in the PR that it's stacked. An audit of someone else's PR follows `audit-pr`.
- Re-read the item's acceptance criteria (**Done when**) and anything the plan says
  about testing requirements or risks that applies to it. Then check it against step 4's
  **If** lines and open each file one matches before planning tests (step 4's lines still apply to what the code shows).
- **Propose several items as one PR** when one means nothing to a user without the
  next, or they share machinery and a review level; then one commit and row each.

## 2. Baseline

Branch first (step 3), so this tests the commit the work starts on. Check what's on the
baseline's ports (`run-locally` step 1): a leftover server can get tested instead. Stop one you
started; one you didn't is the user's: ask before going on, and never stop it yourself. Then run
the profile's **Baseline (all gates)** command, and make no edit until it ends (it tests the tree as
it runs), unless it has a worktree of its own. If it isn't green, fix that first, in its own commit.

**A gate that runs tests is green only when it shows a test count** (`Tests: N passed`): exit 0
alone can be a runner that ran nothing. Read its skips and "not installed" warnings too: a skipped
test isn't a pass. Make it readable: a terse or JSON reporter, or color off (`NO_COLOR=1`,
`FORCE_COLOR=0`), so counts aren't buried in escape codes. A task runner that stops at the first
failing task (Turborepo does by default) hides every later gate: when one gate fails, rerun with its
continue flag (`--continue`) to see them all before fixing anything.

## 3. Branch

Before step 2's baseline: fetch, then `git switch -c <name> --no-track <start>` with the
profile's branch naming. `<start>` is `<remote>/<base>` (stacked: the parent), or its local branch when that has
unpushed commits or there's no remote; without `--no-track` it tracks a remote start. Not for an audit (`audit-pr` section 8).

## 4. Test-first

Use this where there's logic or behavior. Layout, styling, and copy are usually
covered by the a11y, visual, and performance gates instead.

**If the item adds an endpoint or changes who may call one, or touches how a server
reports errors, a health check, a database connection pool, configuration read from
the database, or a switch that's on only in tests (a fake sender, a limit off),** read
`server-boundaries.md` (open it with Read at `<this skill's base directory>/server-boundaries.md`, not by searching: it isn't in the repo) before writing
tests: what to build there, and the tests that are part of it.

**If the item removes code, a route, a schema object (a table, a column, an index),
or a build input,** read `removing-code.md` (open it with Read at
`<this skill's base directory>/removing-code.md`, not by searching: it isn't in the repo) first: how to prove each is unused before it goes.

**If the item restructures code without changing what it does** (splits a large file),
open `refactoring.md` with Read at `<this skill's base directory>/refactoring.md`; **if
its output is a design or research page,** `design-step.md` at
`<this skill's base directory>/design-step.md`. Not by searching: neither is in the repo.

**If a tool the item needs isn't installed (a container image with no Docker), or a
design, fix, or trial rests on how a tool behaves,** open `checking-tools.md` with Read at
`<this skill's base directory>/checking-tools.md` before writing any file, even for an
item with no logic to test. Not by searching: it isn't in the repo.

**If the item changes a published format or a container image,** open
`<this skill's base directory>/published-format.md` or `.../container-image.md` with Read, not by searching: neither is in the repo.

1. Write the failing test at the level that shows the behavior: HTTP, auth, and
   redirects as feature or integration tests; pure logic as unit tests; page and
   build-output behavior as e2e tests (follow `kit-testing:playwright-e2e` if it's
   enabled). A doc that states what the code enforces (an example file, a table of
   defaults) gets a test that checks it against the code (parses the example with the
   real validator): one failed when a default changed.
2. **Run it and confirm it fails for the right reason.** It should be the assertion or
   a missing module, not a typo or a bad import. Save the failure line for the PR.
   A new test that passes before its code exists is suspect, more so one written
   while fixing review findings after a signature change: in one repo, three such
   tests passed only because the old code misread the new argument and did nothing.
   Give each one a mutation (step 5), including tests added in step 6's fixes. Before a
   tests-only commit, run the type checker too: Vitest strips types without checking.
3. Implement the smallest change that makes it pass. Prefer pure, testable functions;
   keep framework and template files thin. A plan's or a review's claim about how
   a platform treats an input is a hypothesis: probe it before coding to it.
4. Remove code the change leaves unused. Don't add abstractions, caching, or docs the
   item didn't ask for.

**When something can't run in the test environment** (a canvas library needing a native
backend jsdom lacks, a native binding), add no heavy dependency: keep what touches it a
thin wrapper with no branching, test the logic it calls, mock the wrapper in parents'
tests, and check it in a browser (`kit-browser:browser-check` if it's enabled). Record
why where the rules above put conventions, never in the profile, so no one "fixes" it.

When a fix contradicts an existing test, that test is probably encoding the bug.
Change it on purpose and call it out in the PR. Never delete a test just to get green,
and never silence a lint or type error to get there (an inline suppression, a baseline
entry): fix the code, or follow `kit-ci:quality-gates` step 5 (if it's enabled).

## 5. Verify, including that the tests can fail

- Run the full baseline again. Everything must be green. Run the profile's command,
  not gates typed by hand, and read each gate's result before committing; never chain
  `git commit` onto a gate run. In one repo a hand-typed line ran the e2e suite, then
  the unit gates, then the commit: e2e had a failure, and the commit went in with it.
- **Mutation check:** break exactly what you added (revert the implementation, blank a
  field, remove an integration) and confirm the test written for it fails, for its
  reason (an unrelated test failing doesn't count; for a type or build input, the
  type check or build failing does), never while a review or the baseline reads the tree. Then put it back. Copy the file to the scratchpad (or a `mktemp -d` if there isn't one, its printed path written into each command) first, and restore it from the copy. Never use
  `git checkout -- <file>`, which throws away uncommitted work. A test that still
  passes is vacuous, so fix the test. If the test or build command writes build
  output, run it once more after restoring: otherwise what's on disk was built from
  the broken code, and the next step would look at that. For several single-line
  mutations, load `kit-testing:review-tests` (if it's enabled): its step 2 sends you
  to the `mutate.sh` script at that skill's base directory, which does the backup, the
  exact-match check, and a byte-identical restore (open `mutation.md` there with Read to see how).
  Without it, do each by hand as above, one at a time.
- **No gate checks a link to a site that refuses bots** (999, 401, 403, 429): ask the
  user to open it logged out, and list it under the PR's "Left for the user" until they have.
- For user-visible changes, run the app (`run-locally`) and look at it
  (`kit-browser:browser-check` if it's enabled) at the profile's viewports and themes.
  Read the screenshots: a passing run only proves there were no errors.
- Tick the item's **Done when** explicitly, and in the plan file if it's a checklist.

## 6. Review before pushing

Before **each** commit that adds or changes tests or behavior, this first one and the follow-up
commits that fix review findings alike, run `kit-testing:review-tests` in **quick mode** (if it's
enabled) on what you're about to commit, and fix its blockers yourself first: a test left focused, a
behavior with no test, a hard wait are cheaper to catch now than in review.

Commit locally, then run `/code-review` on the branch (Skill tool, `skill: "code-review"`, `args:
"high <base>...HEAD"`; `medium` for docs- or config-only changes). Never use `max` or `ultra` unless the
user asks: they are the costly multi-agent levels. It reads the session's checkout, the files around each
hunk too: for a branch in another worktree, start there, or give `<base>...<branch>` and nothing after it (a path becomes the target) from a clean checkout, and expect those files to be that checkout's.
It reads the tree for minutes: make no edit until it returns, even one asked for.

**Name `<base>` so the range holds only this branch's commits.** Fetch the remote the PR
targets first. The candidates are the base branch's remote-tracking ref (`<remote>/<base
branch>`; `git branch -r` lists them, and the remote isn't always `origin`) and its
local branch; for stacked work, the parent branch's two. Use the one that leaves the
fewest commits in `git rev-list --count <candidate>..HEAD` (`..<branch>` from another
checkout), and the remote-tracking ref on a tie. A local base that's behind the remote,
under a branch cut from or rebased onto the newer one, puts everything merged in between
into the range: a review once read another PR's code this way. A stacked parent with
commits you haven't pushed is the opposite case, and the count picks the local one.

- Fix confirmed findings in follow-up commits and re-run the baseline. A test a fix adds gets its
  mutation check (step 5) too. **Then review the fix commits, corrections too:** run `/code-review`
  again at the same level, with the last commit a round read as `<base>`. Repeat until a round's
  fixes change no code and no rule (fixes to only a comment, a test's name, or a count in prose
  don't count), or three rounds have run: the PR then lists each commit no round read and what it touches. In one repo a second
  round found three new defects, and audits kept finding more in fixes no round had read. If it
  finds several more in one feature, ask if the design draws them (a redesign fixed seven).
- Rejecting a finding is fine. Say why in the PR.
- If the branch changes tests, run `kit-testing:review-tests` (if it's enabled) in
  **full mode** next, and include its report in the PR.

## 7. Commit and PR

**First, record what the item taught.** Before the PR, not at the end of the session: sessions often
end without a wrap-up, and a lesson not written down by then is lost. Look back over this item for
what cost time and what the user corrected, and record each one where `wrap-up` step 3's table says
it goes (load that skill; do only its step 3). Two rows feed the shared kit:

- **a lesson that would help any repo** (a trap in a common tool, a better step in
  a kit skill): a Kit candidate line in `.claude/kit-candidates.md`
- **a procedure that would work in another repo with different facts** (a debugging
  routine, a test matrix): a local skill here *and* a candidate line pointing to it

Commit the repo files among them with the item's work: this skill's commit rule
applies here, not `wrap-up`'s "only with the user's go-ahead". List them under
**Lessons recorded** in the PR, whichever body it uses, or write "none" there.

Then:

- Keep commits small, and commit tests with or before the code they drive. Message: an
  imperative summary line, then a body that explains why, ending with the attribution
  lines from the system reminder. Say what a fixed bug did to users only once you've
  reproduced it, or a mutation restoring the old code showed it.
- **Formatting-only changes, or one change split into several commits:** read
  `commits.md` (open it with Read at `<this skill's base directory>/commits.md`, not by searching: it isn't in the repo) before committing.
- **Before a push or a PR, read the settings: they decide what the go-ahead is**
  (`.claude/settings.json`, `.claude/settings.local.json`, `~/.claude/settings.json`).
  **Without the ask rules `project-profile`'s `check-installs.sh` lists, ask in chat and
  wait before any push or PR.** With them, Claude Code's prompt *is* the go-ahead for
  this item's pushes (its branch, its CI fixes within `kit-ci:watch-pr-ci` section 5's
  limits if it's enabled, a merge of its base) and for opening or editing its PR: don't
  also ask in chat, and don't close a plan by saying the push waits for the user's
  approval, since the prompt is where they give it. Before each push or PR command, say
  what it does: the branch and remote, or the PR's title and body. Then run it in a form
  those rules match (`git push -u <remote> <name>` the first time, then `git push …`;
  `gh pr create …`): an ask rule prompts in every
  interactive mode, bypass included, and over a hook's allow (Claude Code's permissions
  docs). Each push gets its own prompt; if one ran without a prompt, stop and tell the
  user. A refused call is a no (a headless run refuses what a rule would ask): report
  it, and never rephrase the command around the rule. With the rules or without, these
  need a chat go-ahead first: a merge or close, a workflow run (`gh workflow run`, or any `gh run rerun` but the one `kit-ci:watch-pr-ci` step 4 allows on your own PR, if it's enabled), a deliberately breaking
  `TEMP:` commit, a script that pushes. A chat go-ahead covers the same pushes as the
  prompt does. Any other later edit needs a new one. Target the profile's base branch,
  or the parent branch for stacked work. Use the profile's **PR body** if it defines
  one. Otherwise read `pr-body.md` (open it with Read at `<this skill's base directory>/pr-body.md`, not by searching: it isn't in the repo) and use
  its template. In either body, a test plan's count of tests, gates, or mutations names the command that showed it.
- **Changing the body of an open PR: start from the body it has now** (`gh pr view <n>
  --json body -q .body > <file>`, edit it, `gh pr edit <n> --body-file <file>`): skills
  add sections after it opens (CI results, a test review) that a new body would erase.
- After pushing, CI must be green before the work counts as done (`kit-ci:watch-pr-ci`
  if it's enabled). "No checks reported" right after a push means the run hasn't
  registered: find it by the pushed SHA (`kit-ci:watch-pr-ci` step 1). If none appears,
  the PR may conflict with its base (no `pull_request` run without a merge commit):
  check `gh pr view <n> --json mergeable`, fetch, merge `<remote>/<base>` in, push.
- **If the change affects commands, conventions, or file layout,** update `CLAUDE.md`,
  the README, and the profile. For each name the diff changes (a script, a workflow
  trigger, a config key, a version), run `git grep -n '<name>' -- '*.md'` and fix or
  confirm every hit in this PR (one PR left the README's CI-trigger line wrong). Keep
  counts and durations, and values copied from config, out of prose docs (profile lines
  that ask for them excepted): link the source; counts go in the PR's test plan.
- **When the item finishes a phase of the plan,** audit the docs against the code once,
  and grep them for "not yet", "today", and "no … yet" near what the phase added
  (delegate with `kit-agents:delegate` if enabled, and verify each finding).
- If the session is ending, run `wrap-up` to clean up, record anything missed
  above, and leave a handoff.
