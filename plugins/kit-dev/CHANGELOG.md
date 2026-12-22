# Changelog: kit-dev

What changed in each version for a repo that uses this plugin, newest first, and what
that repo has to do, if anything. A version is released when it reaches `main` (the date is its tag's, in UTC); its
tag is `kit-dev--v<version>`. Versions before 1.0.0 are in the tags and the git history.

## 1.18.1 (2026-12-22)

- `work-step` step 1: after re-reading the item's **Done when**, check the item against
  step 4's **If** lines and open each file one matches before planning tests (step 4's
  lines still apply to what the code shows). An endpoint only some callers may use skipped `server-boundaries.md` in about
  one run in twenty before this.

Nothing to do.

## 1.18.0 (2026-12-21)

- `work-step`'s default PR body (`pr-body.md`): in the test plan, each count, and each
  "all" or "every" about tests, gates, or mutations, names the command that showed
  it; the baseline's counts are from a run that had the last code change in its tree,
  and name that commit; the mutation line says how many were tried.
- **`work-step` step 7 asks for the first of those in any PR body,** one the profile
  defines included: a test plan's count names the command that showed it.
- `work-step` step 7: every workflow run and rerun needs a chat go-ahead except one:
  `watch-pr-ci`'s single rerun after an infrastructure failure (a job that got no
  runner, say) on your own PR.
- `project-profile` says the ask rules don't cover `gh run rerun`.
- `audit-pr`: the "CI is green" check also covers jobs that aren't required: a PR that
  says CI is green over one that failed, was cancelled, or never ran is wrong, unless
  the job is skipped by its own condition on every PR. The audit's own last CI comment
  names such a job too, and the report's `ci-not-run` kind carries the same exemption.

Nothing to do. PR bodies written from now on carry the command beside each count.

## 1.17.0 (2026-12-20)

- **`work-step` step 6 reviews every fix commit.** After a `/code-review` round's
  fixes are committed, it runs another round on those commits, corrections included
  (before, only when the fixes added behavior). It stops when a round's fixes change
  no code and no rule, or after three rounds, and the PR then lists each commit no
  round read. `pr-body.md`'s review line asks for each round and those commits.
  Expect one or two more review rounds on an item whose first round had findings.
- **`audit-pr`'s report has one form,** in a new file next to the skill,
  `report-form.md`: a table with a row for each finding (severity, kind, the commit
  it came from and whether a review had read it, how it was shown, the resolution),
  then a paragraph each. Reports written before this stay as they are.
- `audit-pr`'s lens 8 asks for the auditor's own mutations, one for each
  behavior the diff adds, and runs `kit-testing:review-tests` in full mode only for a
  diff that is mostly tests or changes more than about 30 test files. Section 4's
  "Tests can fail" row sets those mutations beside the PR's own list, adds another
  where one repeats it, and says what to do when the PR lists none. The lens's
  mutations are restored from a copy, never with `git checkout`, and a report for a diff
  that doesn't call for full mode says it wasn't run.
- `audit-pr` section 5: a commit the PR lists as read by no round, after rounds
  that stopped as `work-step` allows, is read by the auditor, and its missing round
  isn't a finding; an unlisted one, or one after the last trial or run, still is.
- `audit-pr` reviews its own fix commits by the same rounds (its report lists any
  no round read), counts a fix commit as covered when a later round read it, and puts a browser check's screenshot links in
  the report, never in the PR body.
- `work-step`'s opening names the profile's **Stack** and **Run** sections for an
  item that changes a published format or builds an image, and step 2 reads the
  baseline's skips and "not installed" warnings: a skipped test isn't a pass.

Nothing to do.

## 1.16.0 (2026-12-20)

- `work-step` has two new files next to it, opened from step 4 when the item changes
  one: `published-format.md` (a format other programs or people read or write: the
  version rule, the files that change together in one commit, the tests that tie the
  doc to the schema) and `container-image.md` (any image the project builds, and a
  program that builds images of other projects).
- `audit-pr`'s lenses: a format change, and code that builds a container image.
- Two new profile lines: **Stack → Published formats** and **Run → Images**. To do:
  fill them in, or write "n/a" (`project-profile`'s `check-profile.sh` lists them).

## 1.15.1 (2026-12-19)

Lessons from the repos that use the kit. Nothing to do.

- `work-step` has three new files next to it, each opened when it applies:
  `checking-tools.md` (before a design or fix rests on a tool's behavior, a trial of
  one, or an item whose main tool isn't installed), `design-step.md` (an item whose
  output is a design or research page), and `refactoring.md` (splitting a large file
  without changing what it does).
- `work-step`'s steps: propose several items as one PR when one needs the next, or they share machinery and a review level; a
  gate that runs tests is green only with a test count; run the type checker before a tests-only
  commit; a mutation counts when the test written for it fails, for its reason, and
  is done by hand without `kit-testing`; no edit while a review reads the tree; a
  second review finding more in one feature asks about its design; a message says
  what a bug did to users only once that was reproduced; a doc that states what the
  code enforces gets a test that reads it.
- `audit-pr`: a tenth lens opens `lenses.md`, for validators and parsers, records of
  what was built, controls that replace themselves, and set-up run on import. A test
  plan's "tests can fail" claim gets its own row, and the report an **Outside the
  diff** part, not counted as findings.
- `run-locally` has **Shell traps**: zsh's word splitting, a `$(a || b)` fallback,
  and the Unix socket path limit.
- `wrap-up` removes the sessions headless runs left in the directories made for them
  (`claude purge`), and a handoff
  says whether something to copy was seen to exist.
- `project-profile`'s **Check installs** points to a free, offline check that the
  skills load; `server-boundaries.md`, to the tests for user text in errors and logs.

## 1.15.0 (2026-12-19)

- `audit-pr` always posts its report as a new PR comment headed "Audit report", never
  as a part of the PR description, so it shows that an independent audit came after
  the PR was opened. If your profile's **Audit → Report** line says the PR body,
  change it: the skill now posts a comment either way, with CI's result in a second
  short one headed "Audit report: CI", and leaves the description as the author wrote
  it. "Chat only" and a go-ahead of its own still work.

## 1.14.1 (2026-12-17)

- `work-step`, `project-profile`, and `audit-pr` point to each file next to them (or, for
  `audit-pr` and one line of `work-step`, in `review-tests`) by its path from
  the skill's base directory (`server-boundaries.md`, `removing-code.md`, `commits.md`, `pr-body.md`, the
  templates, the check scripts, `untrusted-input.md`, `review-tests`' `mutate.sh`), and say to open the ones to read with Read rather
  than search for them: an agent that searched the skill's directory by a repo-style
  pattern found nothing and went on without the file. Nothing to do.

## 1.14.0 (2026-12-17)

- `project-profile`'s **Check installs** has a new last step: it offers
  `permissions.allow` rules for the commands your profile's **Test** section names
  (the baseline, one test, scoped runs), so a session doesn't stop to ask before each
  gate run. It skips `n/a`, template-comment, and `(unverified)` lines, offers one
  narrow rule per command, never one that runs anything (`npm run *`, `npx *`), and
  none for a push or a PR: your `permissions.ask` rules still win. It says which
  narrow rules auto mode drops (`python -m pytest *`) and what to use instead. An allowed gate
  still runs whatever the repo's scripts and test configs say.
  Nothing to do; the next check offers them, and you can decline.

## 1.13.0 (2026-12-15)

- `check-installs.sh` prints what changed, not only where to read it: for each
  plugin that is behind, its `CHANGELOG.md` entries above your installed version, up
  to the catalog's, under the file's path. `--tsv` is unchanged.
- `project-profile`'s **Check installs** offers a line for your `CLAUDE.md` that
  sends every change to how the app behaves through `work-step`, however small. On
  Sonnet a one-line change loaded `work-step` in 10 runs of 10 with the line and in
  none of 10 without it, so small changes were made with no baseline, test, or
  review.
- `work-step` step 2 says to make no edit while the baseline runs, and step 6 says
  which checkout `/code-review` reads when the branch is in another worktree.
- `audit-pr` reviews its fix commits as `<head>...audit-<n>-fixes`: they're in a
  worktree of their own, so the range names the branch, not `HEAD`.

To do, if you want small changes to go through the workflow: ask Claude to "check
the kit installs" and say yes to the `CLAUDE.md` line, or add it yourself:
"Every change to how the app behaves goes through the `kit-dev:work-step` skill,
however small (a one-line rule, a changed default): load it before the first edit."

## 1.12.0 (2026-12-14)

- `audit-pr` posts its report unless you say not to. It still shows you the
  findings and its list of decisions first and waits for your answer. Then the
  report goes on the PR whichever way the findings went (fixed, left, or a
  follow-up), where the profile's **Audit → Report** line says, or as a PR comment
  headed "Audit report" when the line doesn't say. Before, it stayed in chat until
  you asked. When the audit pushes fixes, the report goes up right after the push
  with CI marked pending, and CI's result is added afterwards (to the same part of
  the body, or in a second short comment). The same goes for a report with nothing
  fixed, posted while CI is still running.
  The template's **Report** comment says the same. Check your profile's **Audit →
  Report** line: your answer to the decisions now counts as the go-ahead to post
  (never to push: a push is still approved as before). Where your settings have the
  ask rule for PR edits, an edit of the PR body still stops at Claude Code's prompt;
  a comment doesn't.
  To keep reports off the PR, write "chat only" there; to be asked each time, say
  the post needs a go-ahead of its own. A line that already says either needs no
  change. A branch with no PR still gets its report in chat.

## 1.11.1 (2026-12-14)

- `project-profile`'s **Check installs** says that trusting the folder can fetch
  the enabled plugins without recording an install for the repo, so the check calls
  them `MISSING` until the project-scope install. Nothing to do.

## 1.11.0 (2026-12-14)

- New skill, `audit-pr`: audit a PR or branch another session or person wrote. It
  reads the diff before the PR's claims, goes through a fixed list of lenses aimed at
  what an author's own review misses, checks each claim in the test plan again on a
  clean copy of the head, finds the commits no review covered, counts a finding
  only once it's reproduced, and changes nothing until you say to fix or to post.
- The profile template has a new **Audit** section (**Gates**, **Lenses**,
  **Probes**, **Report**) and a **Branching → Audit fixes** line.
- `work-step` steps 1 and 3 point an audit of someone else's PR to `audit-pr`. Where
  its fixes go is now **Branching → Audit fixes**, with the same default as before:
  the audited PR's own branch.

To do: run `check-profile.sh` and fill in the new lines, or write `n/a`. A profile
that already has an **Audit** section from a local `audit-pr` skill: rename its
lenses line to **Lenses**, and delete the local skill once the kit's is installed
(they share a name, so both would load).

## 1.10.0 (2026-12-13)

- `work-step` has two new files it reads when they apply: `commits.md`, for a change
  split into several commits (check what's staged after `git rm`; run each commit's
  tests with `git rebase --rebase-merges --exec` from where the branch forked) and for formatting-only changes (moved there from
  step 7, unchanged), and `removing-code.md`, for proving code, a schema object, a
  database index, or a build input unused before removing it.
- `work-step` creates the branch before the baseline, so the baseline tests the commit
  the work starts on (step 2); fetches and creates it with `--no-track` (from the local base when that has unpushed commits or there's no remote), and pushes it
  the first time with `-u` (steps 3 and 7); keeps mutation checks away from a tree a review or baseline reads, puts an audit's fixes
  on the audited PR's branch (step 1), measures options against a limit before
  offering them, leaves a link to a site that refuses bots for the user to open
  (step 5), and greps for "not yet" and "today" in the phase-end audit.
- `run-locally`: when a dev server keeps serving stale data after a change it loads at
  startup, check the production build first.

Nothing to do.

## 1.9.1 (2026-12-13)

- `wrap-up`'s description is now strict YAML (it had an unquoted `: `, which a strict
  parser such as Ruby's refuses), with the same triggers.
- `work-step`'s mutation check and `project-profile`'s settings backup say where the
  copy goes when a session has no scratchpad (a `mktemp -d`).
- `work-step`'s push rule leads with reading the settings, with the no-rules case
  (ask in chat first) beside it. About one plan in eight had closed by saying the
  push would wait for approval when the permission prompt was the approval. What it
  does at the push is unchanged.

Nothing to do.

## 1.9.0 (2026-12-13)

- `work-step` reads `server-boundaries.md` when an item adds a switch that's on only
  in tests (a fake mail sender, a rate limit turned off). Its new section asks for
  the check that refuses such a switch in a real install to fail closed: honor the
  switch only when a marker the test setup sets says it's a test run, never by
  matching one production value; treat a marker value it doesn't know as a real
  install; test every branch, including no marker at all; and keep one test with
  the protection on.

Nothing to do. An existing switch guarded by a "production" match is worth
revisiting.

## 1.8.0 (2026-12-12)

- `work-step` reads `server-boundaries.md` when an item changes who may call an
  endpoint. Its new section asks for two tests agents skipped in trials: one that
  lists the app's routes from the router and fails on a route with no authorization
  rows (one table of route × caller → allowed, 401, 403, or 404), and rows for the
  routes already there, not only the new one. Its mutation list gains policy checks.

Nothing to do.

## 1.7.0 (2026-12-11)

- `work-step` no longer asks twice before a push or a PR. When the ask rules
  `check-installs.sh` lists are in the settings (the repo's or your own), it says
  what it's about to push, or the PR's title and body, and runs the command:
  Claude Code's prompt is your go-ahead. That covers the item's own branch, its CI
  fixes, a merge of its base, and opening or editing its PR. Without the rules it
  asks in chat first, as before, and a merge, a workflow run, or a deliberately
  breaking commit always gets a chat question. A headless run refuses what a rule
  would ask, and `work-step` reports that.
- `project-profile` says what adding the rules changes for `work-step`.

Optional: to get the single prompt, add the rules `check-installs.sh` lists.

## 1.6.1 (2026-12-10)

- `work-step` loads on a plain bug report ("fix this bug", "X is wrong, can you fix
  it?"). Its description named bug fixes, but Sonnet didn't load it unless the
  request also mentioned a PR, so a fix could skip the branch, the regression test,
  and the review. A small feature request may still not load it: name the skill, or
  ask for a PR, when you want the whole workflow. What the skill does hasn't changed.
  Nothing to do.

## 1.6.0 (2026-12-10)

- `work-step` has guidance for a server's failure paths, in a new file it reads when
  an item touches them (`server-boundaries.md`): an API that tells "not found" from
  "the database failed" and hides internal errors from clients, configuration read
  leniently and written strictly, pooled connections that die while idle, and a health
  check with a time limit that doesn't use up the pool. Each comes with how to test it.
- `project-profile`'s **Check installs** offers the `skillListingBudgetFraction`
  setting to a repo used on a 200k-token model, where kit skills otherwise lose their
  descriptions. **To do:** if that's yours, run the `project-profile` skill, or add
  `"skillListingBudgetFraction": 0.03` to `.claude/settings.json`.
- Both skills say their supporting files are in the skill's own directory, not the
  repo: agents had looked for such files in the repo.

## 1.5.0 (2026-12-09)

- `check-installs.sh` lists the `permissions.ask` rules this repo's settings lack for
  commands that push, change a PR, or run a workflow. With them, Claude Code asks each time,
  whether or not `work-step` (which has the rule) is loaded. It's a note: the exit
  codes and `--tsv` don't change. **To do:** run the check, and add the rules it prints
  to `.claude/settings.json` if you want the prompt.
- `work-step` says to run the profile's baseline command before committing, not gates
  typed by hand, to read each gate's result first, and never to chain `git commit` onto
  a gate run. It also says what a go-ahead to push covers:
  that PR's CI fixes and merging its base in, not other later edits.

## 1.4.0 (2026-12-09)

- `check-installs.sh` prints the pointer to `check-profile.sh` last, after the steps
  to fix or the closing line, as the next thing to run. A failed refresh still says
  why it exits 2 after it. Its exit codes don't change.
- The candidates file's opening comment says how a longer entry is laid out (further
  lines indented under it, a second paragraph indented too; an unindented line is
  read as malformed), and that two lessons are two entries, since an entry has one
  status. `wrap-up` and `project-profile` point there for a longer candidate. **To do:**
  `check-profile.sh` now reports `comment` for `.claude/kit-candidates.md`. Replace
  that file's opening comment with the one in `kit-candidates-template.md` (the
  `project-profile` skill's **Apply a harvest report**, step 4), or apply the kit's
  cleanup patch when one comes, which does it.
- `run-locally` keeps the server log in the scratchpad, or in a `mktemp -d` when there
  isn't one (its path written into each later command, and removed at cleanup). It
  never uses a fixed name in `/tmp` any more.

## 1.3.2 (2026-12-09)

- `work-step`: the default PR body template moved, unchanged, to `pr-body.md` next to
  the skill, which step 7 now points to. This makes room in the skill for later
  lessons. Nothing to do.

## 1.3.1 (2026-12-08)

- `work-step`: when fixes for review findings add behavior, `/code-review` runs
  once more on those commits; a plan's or a review's claim about how a platform
  treats an input is probed before the code is written to it; for readable test
  counts, a terse reporter comes before turning color off.
- `wrap-up`: closes a browser that a browser MCP server opened for the session.
- Nothing to do.

## 1.3.0 (2026-12-07)

- New: `check-profile.sh`, next to `check-installs.sh`. It compares this repo's `.claude/project-profile.md` with the profile template and lists each heading or line the profile lacks (and a Kit candidates section still to move out, or a candidates-file comment that isn't the template's), so a line a release added is found in one run instead of when a skill stops to ask for it. `project-profile` runs it under **Update** and **Check installs**. Run it after updating: exit 1 lists what to add.
- `check-installs.sh` prints three more things in its report (the `--tsv` rows and the exit codes are unchanged): for a plugin that is `BEHIND`, the path of its `CHANGELOG.md`; the command that runs `check-profile.sh` from the refreshed catalog, which is the copy to use right after an update; and each local skill in `.claude/skills/` that has the name of a skill in an enabled kit plugin, since both load. With the user's go-ahead, delete such a skill once its repo facts are in the profile, or rename it if it holds a workflow only this repo has.
- `project-profile`'s **Create** says the same about a local skill with a kit skill's name.

## 1.2.3 (2026-12-07)

- Added this changelog, and `project-profile` says to read a plugin's changelog before updating it. Nothing to do.

## 1.2.2 (2026-12-07)

- When a harvest report marks a Kit candidate covered, the shortened line keeps "Local skill: `.claude/skills/<name>/`." if it named one (`project-profile`, **Apply a harvest report**, and the candidates file's comment). The kit now holds that skill: delete the local one once this repo has the release.
- Eval cases only otherwise. Nothing else to do.

## 1.2.1 (2026-12-07)

- Shorter descriptions for `project-profile`, `wrap-up`, and `add-package`, with the same trigger phrases. Nothing to do.

## 1.2.0 (2026-12-07)

- `work-step` records what an item taught before the PR (the start of its step 7): a quirk goes to the profile, a rule to `CLAUDE.md`, and a lesson that would help any repo to `.claude/kit-candidates.md`. A procedure that would work in another repo becomes a local skill plus a candidate line that points to it. PR bodies gain a **Lessons recorded** section.
- `work-step` names the review range by a rule: after a fetch, whichever of the base branch's remote-tracking ref and its local branch leaves the fewest commits before `HEAD`. A local base that was behind the remote used to put other merged work into the review.
- `wrap-up` names the one case where a lesson lives in two places (a portable procedure), and updates a candidate line `work-step` already wrote.
- Nothing to do.

## 1.1.0 (2026-12-07)

- A Kit candidate's `deferred` status now means "the kit is waiting on a condition the harvest named", not "waiting for another repo".
- A candidate for a skill the kit doesn't have targets `new: <plugin>:<name>` and names its local skill by path.
- The format comment at the top of `.claude/kit-candidates.md` changed to say so. A harvest's patch brings yours up to date; nothing to do by hand.

## 1.0.0 (2026-12-06)

- **Breaking: Kit candidates left the project profile.** They live in `.claude/kit-candidates.md` now, and the profile template no longer has a **Kit candidates** heading, so the skills that read the profile at every start no longer read the whole list.
- **What to do:** move the section out of your profile once. Either apply the patch the kit's maintainer sends (`git apply`; it creates the file and removes the section), or follow `project-profile`'s **The Kit candidates file**. Update this plugin to 1.0.0 or later first: an older `wrap-up` puts the section back.
- `wrap-up` writes candidates to the new file and offers the move itself the first time it has one to write.
