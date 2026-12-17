---
name: review-tests
description: Review a branch's tests (unit, integration, or e2e) the way /code-review reviews code. Quick mode, before a commit or push, reads the diff for changed behavior with no test, tests left focused or skipped, missing assertions, and hard waits. Full mode, before a PR, also proves each new or changed test can fail (mutation), maps coverage through refactors and deletions, and checks flakiness. Use when asked to "review my tests", "check the tests before I commit" or "before I push", "quick test review", after /code-review on any branch that changes tests, before rewriting or deleting tests, and for test-suite audits.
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

Work in the scratchpad (`$SCRATCH` below: this session's scratchpad directory, or a
`mktemp -d` if there isn't one, its path written into each command, since a variable
doesn't outlive one). Never let it expand to an empty string: `"$SCRATCH/base"` would
become `/base`, at the filesystem root. When you finish, `git status --short` must
show only intended changes: no scratch specs, mutated sources, or stashes.

## Quick mode (before a commit or push)

1. **Scope:** exactly what's about to be committed or pushed.
   - **A commit:** `git diff --cached` if anything is staged; otherwise
     `git diff HEAD` (staged and unstaged: what a commit of this work will hold).
     Neither shows untracked files (often a feature's new modules and tests): append
     each one `git ls-files --others --exclude-standard` lists that the commit adds
     with `git diff --no-index /dev/null <file>` (exit 1 means it found changes).
   - **A push:** `git diff @{upstream}..HEAD`, or `git diff <base>...HEAD` when the
     branch has no upstream (section 0 says how to name `<base>`). Uncommitted changes aren't pushed: leave them out.

   Save the diff to a file in the scratchpad (the coverage agent reads it there).
   List the changed source files and the changed test files. If neither tests nor
   behavior changed, say so and stop.
2. **Go through `quick-checklist.md`** (open it with Read at `<this skill's base directory>/quick-checklist.md`, not by searching: it isn't in the repo; with e2e in scope, as
   section 0 defines it, part 1 of `<this skill's base directory>/e2e-review.md` too) for every changed test,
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
  Name `<base>` so the range holds only this branch's commits: fetch, then of the base branch's
  remote-tracking ref and its local branch (a stacked branch: its parent's two), take the one with the fewest
  commits in `git rev-list --count <candidate>..HEAD`, the remote ref on a tie (why: `kit-dev:work-step`
  step 6, if it's enabled). If no tests changed, say so and stop.
- **Audit:** the directories the user or plan names: an audit of a test suite. A
  PR audit (`kit-dev:audit-pr`, if it's enabled) reviews its branch in Branch scope.
- **E2E in scope** (Playwright specs, page objects, e2e support files or config, a
  test id or name a spec relies on): read `e2e-review.md` (open it with Read at
  `<this skill's base directory>/e2e-review.md`, not by searching: it isn't in the repo) now. Its reading list
  joins section 1, its runs section 4, its mutation notes section 2, and it adds a
  map of user flows to specs.
- **Untrusted text in scope** (code that redacts, masks, parses, exports, or prints
  in an error or log text a user or another system supplies): read `untrusted-input.md` (open it with Read at
  `<this skill's base directory>/untrusted-input.md`, not by searching: it isn't in the repo) now. Its checks join sections 1 and 2.

Save the current test list: `vitest list`, `pest --list-tests`,
`playwright test --list`, `pytest --collect-only -q`, or the profile's equivalent →
`$SCRATCH/after.txt`.

## 1. Intended vs. current behavior

For each test in scope, read the name and the assertions and ask: is this what the
product *should* do, or just what the code happens to do? Red flags:

- Authorization tests asserting "everyone can", unless the route is public on
  purpose and the test says so (an authorization table's row for it).
- Tests that mock the very thing they claim to test.
- Snapshots generated from the code rather than from a spec.
- Assertions only on status 200, "renders", or "has prop", with nothing about content
  or side effects.
- Security-relevant behavior with no negative case (a guest, a lower role, the same
  role in another tenant, another user's resource).
- Expectations hardcoded when they should come from the source (titles, counts, URLs).
- A test that something is blocked that checks only that it failed. Assert what
  blocked it: a request to another site fails under cross-origin rules too, so one
  passed with the content security policy removed until it read the
  `securitypolicyviolation` event.
- A test that promises "for every input" but checks a few hand-picked examples. Test
  every input when the space is small, or a dense grid when it isn't. In one repo, a
  contrast test claimed every brand color met WCAG AA and passed with 6 samples; an
  exhaustive 16×16×16 grid found 38 failing colors.

- A check the app wrote itself for a format a real tool parses (YAML, a URL, a date,
  a version), tested on hand-picked strings alone. Its tests should feed the same
  inputs to that tool and compare what each returns: the value, not only whether it
  was accepted. In one repo two review rounds each found gaps in a hand-written
  plain-YAML check; the same 32 inputs through a YAML parser found another in a
  minute, and comparing values found one more (`true`, `~`, and `123` parse, as
  something other than text).

List every questionable test with the behavior you think was intended. When it isn't
clear, ask the user. Don't quietly change expectations.

## 2. Can each test fail? (mutation)

**Manual mutation, for every new or changed test.** Break the *app* behavior the test
claims to check, not the test itself:

| Test asserts | Mutation |
|---|---|
| forbidden / redirect for a role | delete the policy check or middleware |
| validation error | remove the rule |
| a rule kept in data (a schema's pattern, length, or minimum; a config limit) | remove the rule from the data file, not only from code |
| an element, link, label, or prop exists | remove or rename it at its source |
| an attribute or state (`aria-current`, `href`, `noindex`) | change the logic that sets it |
| build output (sitemap, robots, generated files) | remove the integration or file |
| cache invalidation / side effect | comment out the hook that does it |
| state logic (store, composable, reducer) | change the update logic |
| CSS or reduced-motion behavior | delete the rule |

**Procedure: read `mutation.md` (open it with Read at `<this skill's base directory>/mutation.md`, not by searching: it isn't in the repo) before the first mutation.** It
covers `mutate.sh` (at `<this skill's base directory>/mutate.sh`, not in the repo) for single-line mutations, how to read its
kills, the manual procedure for the rest, and a mutation tool's run. Either way, run
them where no review or baseline is reading the tree, restore every file from a backup taken before its first mutation, never with
`git checkout -- <file>`, and rerun the tests, and any build no test runs, on the
restored code before trusting what they built.

For **content-derived expectations**, do a control run first: change only the content
(flip a flag, edit a title) and confirm everything still passes, which proves the
expectation follows the source. Then add the code mutation and confirm the test fails.
A rule kept in data (the table's row above) is not content: removing it must fail a
test.

A test that still passes under its mutation is vacuous, unless the mutated code isn't
on the path the test takes, or the mutant is equivalent: no input can tell it from the
original, or none can by today's value (`<this skill's base directory>/mutation.md`,
**What a survivor means**). A vacuous test is the most important finding this review can produce. Covering every new test
with at least one mutation matters more than trying many mutations on one test.

**Automated mutation: only when asked for, or for an Audit of a test suite.** A branch review doesn't
run the tool on the profile's **Mutation testing** line (Stryker, Infection,
`pest --mutate`, mutmut, ...) just because the profile names one: the manual
mutations above are the review, so leave the tool out of the plan and the commands.
Run it only when the user or the plan asks for mutation testing, or for an Audit
(the scope above; a PR audit runs it only when the user asks).
Before running it, and when you're handed a report from one, read the "With a
mutation tool" section of `mutation.md`: how to scope it, the coverage driver,
reading survivors, and why a 100% score doesn't end the review. Open it with Read at
`<this skill's base directory>/mutation.md`, not by searching: it isn't in the repo.

## 3. Coverage kept (refactors and deletions)

When a branch deletes or rewrites tests, list the base's tests from a temporary
worktree so your working tree is never touched:

```sh
git worktree add --detach "$SCRATCH/base" "$(git merge-base <base> HEAD)"   # where the branch forked, not the base's tip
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
Run the loop's command once with its output before looping, and check it ran the
number of tests you expect: in a Vitest workspace, a file filter outside the
`--project` named finds no test files and exits 1, so the `|| break` loop stops on its
first run and reports a failure for tests that pass.

If the suite runs in parallel, also run it serially once (and the reverse), since
isolation bugs often show up in only one mode. Then run it once in **shuffled order**
(Vitest `--sequence.shuffle`, Pest `--order-by=random`, pytest with `pytest-randomly`,
Playwright 1.64+ `--shuffle`, or the runner's equivalent) and record the seed of any
failure so it can be replayed. Repeats and serial runs keep the same order, so they miss
tests that depend on running after another one: in one repo, ten repeats and a serial
run were green, and a single shuffled run showed two tests sharing one database. Usual causes: real clock or `now()`
without freezing time, state leaking between tests (cache, globals, DB rows), a callback
still pending when its test ends, queries with no explicit ordering, random fixture
data, and reads that don't retry while the UI is still settling.

Any failure is a finding. Fix it without hard waits, retries, or looser assertions
(`kit-testing:playwright-debug` covers e2e diagnosis).

## 5. Requirements and future-content traps

- If the plan has explicit testing requirements or acceptance criteria, check the
  *suite* (not just the diff) against them. List what's covered, by which test, and
  what's still due in a later item. A requirement whose item is already done but has no
  test is a finding.
- **A protection the e2e setup switches off has no test** (rate limits, email,
  captchas): check it on any branch, whatever the e2e runner. `<this skill's base directory>/e2e-review.md`, part 1.
- Ask "what breaks when real content arrives?" Look for loops or filters that could
  yield zero items without anything failing, and lint rules the conventions claim but
  the config doesn't enforce (put a scratch test with the forbidden pattern through
  the linter, then delete it).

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
- Mutation tool (if run, or a report was handed in): <scope>, score X%; <each survivor: missing test or
  equivalent, and resolution>; <what the tests' expected values were checked against>
- Coverage: N old → M new; <mapping, or "no tests removed">
- Flakiness: <repeat results>
- E2E (if in scope): the three lines from `<this skill's base directory>/e2e-review.md`
- Requirements: <covered>; pending: <list>
```
