---
name: review-tests
description: Review a branch's tests (unit, integration, or e2e) the way /code-review reviews code. Quick mode, before a commit or push, reads the diff and reports findings without running mutations - changed behavior with no test, tests left focused or skipped, no real assertion, expectations edited to match new output, hard waits, brittle locators. Full mode, before a PR, also proves each new or changed test can fail (mutation), maps coverage through refactors and deletions, and checks flakiness. Use when asked to "review my tests", "check the tests before I commit" or "before I push", "quick test review", after /code-review on any branch that changes tests, before rewriting or deleting tests, and for test-suite audits.
---

`/code-review` reads code for bugs and linters enforce style. This review answers what
neither can: **would these tests catch a real regression?** It has two depths:

- **Quick mode**, before a commit or push: read the diff and report, in minutes. It
  finds what reading can find (the section below).
- **Full mode**, before the PR: sections 0 to 6. You have to run things; reading the
  diff isn't enough to know a test can fail.

Read the **Test**, **Branching**, and **Run** (for **Worktree setup**) sections of `.claude/project-profile.md` for the
runners, single-test commands, test directories, mutation tool, and base branch. Load
the skill named on the profile's **Plan → Conventions skill** line, if there is one.
If the profile is missing or those sections aren't filled in, use `kit-dev:project-profile` (if it's enabled) or ask the user. Don't guess.

Work in the scratchpad (`$SCRATCH` below). When you finish, `git status --short` must
show only intended changes: no scratch specs, mutated sources, or stashes.

## Quick mode (before a commit or push)

1. **Scope:** exactly what's about to be committed or pushed.
   - **A commit:** `git diff --cached` if anything is staged; otherwise
     `git diff HEAD` (staged and unstaged: what a commit of this work will hold).
     Neither shows untracked files (often a feature's new modules and tests): append
     each one `git ls-files --others --exclude-standard` lists that the commit adds
     with `git diff --no-index /dev/null <file>` (exit 1 means it found changes).
   - **A push:** `git diff @{upstream}..HEAD`, or `git diff <base>...HEAD` when the
     branch has no upstream (`<base>` is the base branch's remote-tracking ref,
     after a fetch: section 0 says how to name it). Uncommitted changes aren't
     pushed: leave them out.

   Save the diff to a file in the scratchpad (the coverage agent reads it there).
   List the changed source files and the changed test files. If neither tests nor
   behavior changed, say so and stop.
2. **Go through `quick-checklist.md`** (next to this file) for every changed test,
   and for every changed source file ask whether a test covers the change. Read the
   repo's lint config too. A rule lint enforces is still a finding unless lint runs
   before this commit or push (a pre-commit or pre-push hook): CI is too late for
   quick mode's purpose. When it does, say "lint will catch this" instead.
3. **Optionally run the changed test files once**, with the profile's **Test → Unit /
   one test** command, or **Test → E2E** when that line shows how to run one spec:
   a test that fails now is a blocker. Skip it when the run needs a slow build or
   the profile gives no single-file form; say you skipped it, and don't guess one.
4. **Report** with the format at the end of the checklist, most severe first. Quick
   mode isn't a substitute for full mode: say what it didn't check. Who fixes:
   when the user asked for the review, report and let them choose; when another
   skill runs it on its own work in progress (`kit-dev:work-step`, if it's enabled),
   that skill fixes the blockers before committing.

## 0. Scope

- **Branch:** `git diff --stat <base>...HEAD -- <test dirs> <source dirs> <test config>`.
  `<base>` is the profile's **Branching → Base branch** as the remote has it: fetch, then use its remote-tracking ref (`origin/main`, or what `git rev-parse --abbrev-ref <base branch>@{upstream}` prints), not the local branch. A local base that's behind the remote puts other merged work in the diff. With no remote, use the local name; for a stacked
  branch, the parent branch, named the same way. If no tests changed, say so and stop.
- **Audit:** the directories the user or plan names.

Save the current test list: `vitest list`, `pest --list-tests`,
`playwright test --list`, `pytest --collect-only -q`, or the profile's equivalent →
`$SCRATCH/after.txt`.

## 1. Intended vs. current behavior

For each test in scope, read the name and the assertions and ask: is this what the
product *should* do, or just what the code happens to do? Red flags:

- Authorization tests asserting "everyone can".
- Tests that mock the very thing they claim to test.
- Snapshots generated from the code rather than from a spec.
- Assertions only on status 200, "renders", or "has prop", with nothing about content
  or side effects.
- Security-relevant behavior with no negative case (a guest, a lower role, another
  user's resource).
- Expectations hardcoded when they should come from the source (titles, counts, URLs).
- A test that promises "for every input" but checks a few hand-picked examples. Test
  every input when the space is small, or a dense grid when it isn't. In one repo, a
  contrast test claimed every brand color met WCAG AA and passed with 6 samples; an
  exhaustive 16×16×16 grid found 38 failing colors.

List every questionable test with the behavior you think was intended. When it isn't
clear, ask the user. Don't quietly change expectations.

## 2. Can each test fail? (mutation)

**Manual mutation, for every new or changed test.** Break the *app* behavior the test
claims to check, not the test itself:

| Test asserts | Mutation |
|---|---|
| forbidden / redirect for a role | delete the policy check or middleware |
| validation error | remove the rule |
| an element, link, label, or prop exists | remove or rename it at its source |
| an attribute or state (`aria-current`, `href`, `noindex`) | change the logic that sets it |
| build output (sitemap, robots, generated files) | remove the integration or file |
| cache invalidation / side effect | comment out the hook that does it |
| state logic (store, composable, reducer) | change the update logic |
| CSS or reduced-motion behavior | delete the rule |

Procedure: use `mutate.sh` (next to this file) for single-line mutations. Write a spec
in `$SCRATCH`, one mutation per line (an optional fifth field picks a repeated match):

```text
<file>	<exact old text>	<new text, or empty to delete>	<single-test command>	[<match number>]
```

```sh
<this skill's directory>/mutate.sh "$SCRATCH/mutations.tsv" "$SCRATCH"
```

It checks the whole spec first and changes nothing if any old text is missing,
repeated with no match number, or found fewer times than its number (a `sed` that
silently doesn't match makes a mutation look "survived"), or if a test command
already fails on the unmutated code (a typo'd command makes every mutation look
killed). Then, per mutation, it backs the file up, applies it, runs the test,
restores the file, confirms the restore with `cmp`, and adds a row to a Markdown
table for the report (and to a `summary.tsv` whose path it prints, for scripts).
**Read the log of each kill**: a test that fails on an import or compile error proves
nothing about the behavior. A kill marked **`killed?`** has syntax, compile, or
import error text in its log that the passing run didn't print, a hint from a few
languages' errors that doesn't change the exit code. If the test never ran, rewrite
the mutation so the code still builds (mutate a condition rather than delete a line a
following `else` depends on); if the command is itself a type-check or build gate,
the error is the kill.

**Build output after a mutation session.** Restoring the source doesn't restore what a
test built (one repo's screenshots showed the last mutation's broken logo). The script
reruns each test command on the restored code (exit 3 if it isn't green); after
mutations **by hand**, rerun the build or suite yourself before trusting output.

The script matches one exact, single-line string, so **neither old nor new text can
contain a TAB**: drop leading indentation (with a match number if the rest is no
longer unique), stop before a TAB inside the line, or use the manual procedure below.

For a mutation the script can't express (several lines, several files at once):

1. Copy each file to `$SCRATCH` **before its first mutation**. Keep one backup per
   file. If you mutate the same file twice, a second copy would capture the
   already-mutated version.
2. Mutate, then run only the relevant test with the single-test command from the
   profile.
3. Restore from the backup (never `git checkout -- <file>`), then confirm with
   `cmp <backup> <file>` and `git diff <source dirs>`, which should show nothing.

When builds are slow (e2e against a production build), batch related mutations into
one run, restoring each from its own backup.

For **content-derived expectations**, do a control run first: change only the content
(flip a flag, edit a title) and confirm everything still passes, which proves the
expectation follows the source. Then add the code mutation and confirm the test fails.

A test that still passes under its mutation is vacuous. That's the most important
finding this review can produce. Covering every new test with at least one mutation
matters more than trying many mutations on one test.

**Automated mutation, for audits.** If the profile lists a mutation tool (Stryker,
Infection, `pest --mutate`, mutmut, ...), scope it to one module or namespace to keep
runs short. Confirm it actually runs against this test framework before trusting its
score. Most need a coverage driver (PCOV or Xdebug for PHP tools); the profile's
**Mutation testing** line says how it's installed. Escaped mutants in auth, policy, or middleware code are findings. Elsewhere,
judge case by case.

## 3. Coverage kept (refactors and deletions)

When a branch deletes or rewrites tests, list the base's tests from a temporary
worktree so your working tree is never touched:

```sh
git worktree add --detach "$SCRATCH/base" <base>
(cd "$SCRATCH/base" && <worktree setup: copy files> && <install from lockfiles> >/dev/null \
  && <worktree setup: generate> && <list-tests command> > "$SCRATCH/before.txt") || echo "BASE LISTING FAILED"
git worktree remove --force "$SCRATCH/base"
```

The `<worktree setup>` steps come from the profile's **Run → Worktree setup**. If the
base listing fails, fix the setup and rerun; never compare against a missing or empty
`before.txt`. **Don't symlink dependency
directories in** to save the install. Some tools resolve paths from a directory's real
location (Composer's `vendor/` autoloads `App\` and `Tests\` from the original
checkout), so the "base" run would load the branch's code and a removed test could look
covered. Symlink only when the profile says it's safe for that directory.

Map **every** removed or rewritten test to the new test(s) that cover the same
behavior, and put the mapping in the report as a table. Match on what's asserted, not
on names, since titles change in refactors. Old behavior with no new home is a
finding, unless the PR drops it on purpose and says why.

## 4. Flakiness

Repeat the changed tests:

```sh
npx playwright test <files> --repeat-each=10 --workers=4
for i in $(seq 10); do <single-test command> || break; done   # runners without a repeat flag
```

Write the paths in, or use an array (`files=(a b); <cmd> "${files[@]}"`): under zsh an
unquoted `$FILES` isn't split, and one loop reported 0 of 10 green on passing tests.

If the suite runs in parallel, also run it serially once (and the reverse), since
isolation bugs often show up in only one mode. Then run it once in **shuffled order**
(Vitest `--sequence.shuffle`, Pest `--order-by=random`, pytest with `pytest-randomly`,
or the runner's equivalent) and record the seed of any failure so it can be replayed.
Repeats and serial runs keep the same order, so they miss tests that depend on running
after another one: in one repo, ten repeats and a serial run were green, and a single
shuffled run showed two tests sharing one database. Usual causes: real clock or `now()`
without freezing time, state leaking between tests (cache, globals, DB rows), queries
with no explicit ordering, random fixture data, and reads that don't retry while the UI
is still settling.

Any failure is a finding. Fix it without hard waits, retries, or looser assertions
(`kit-testing:playwright-debug` covers e2e diagnosis).

## 5. Requirements and future-content traps

- If the plan has explicit testing requirements or acceptance criteria, check the
  *suite* (not just the diff) against them. List what's covered, by which test, and
  what's still due in a later item. A requirement whose item is already done but has no
  test is a finding.
- **A protection the suite switches off has no test.** E2E often runs with rate
  limits, email sending, or captchas turned off so tests can run in parallel. Then
  nothing notices when the protection is missing altogether: in one repo, sign-in
  through server-side calls skipped the auth library's rate limits entirely (they
  applied only in its HTTP layer), and e2e couldn't see it. For each thing the e2e
  setup disables, look for one test that runs with it **on** and expects the refusal
  (N+1 attempts, then a 429). None is a finding.
- Ask "what breaks when real content arrives?" Look for locators a new element would
  make ambiguous, position-based matching (`first()`, `nth()`), loops or filters that
  could yield zero items without anything failing, and lint rules the conventions
  claim but the config doesn't enforce. To test the lint, put a scratch test with the
  forbidden pattern through the linter, then delete it.

## 6. Report

Fix confirmed findings in follow-up commits and re-run the baseline, or record why a
finding is accepted. Then add this to the PR body. Start from the body the PR has now
(`gh pr view <n> --json body -q .body > <file>`), add the section to that file (or
replace the one an earlier run added), and post it with
`gh pr edit <n> --body-file <file>`, so nothing else there is lost:

```markdown
## Test review (`review-tests`)
- Intent: N tests checked; <questionable tests and resolution>
- Mutation: K tests checked; <mutations>; <vacuous tests found and fixed>
- Mutation tool (if run): <scope>, score X%, <escaped mutants and resolution>
- Coverage: N old → M new; <mapping, or "no tests removed">
- Flakiness: <repeat results>
- Requirements: <covered>; pending: <list>
```
