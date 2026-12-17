# E2E review: what makes a browser test unreliable or hollow

Read by `review-tests` when the scope holds Playwright specs, page objects, e2e
support files, the Playwright config, or a test id or accessible name a spec relies
on. Read it at the start (section 0): parts 2 and 3 add to the skill's sections 4
and 2, so the slow runs happen once. `/code-review` reads the diff for bugs, and the rest of `review-tests` asks
whether a test would catch a regression. Neither knows what goes wrong in a
**browser** test: an action that didn't wait, a locator that matches two things next
month, a spec that passes against a page that did nothing.

It came from one repo's local review skill. Run on its own suite the day it was
written, the reading found a race that 180 green runs hadn't (specs read a value
straight after the page appeared, before the app had published it), and the mutation
step found a spec that passed with its feature removed.

Quick mode does part 1 only, on the changed files. Full mode does all four. The
e2e directory, config, and commands are on the profile's **Test → E2E** and
**Test → Test locations** lines (`<e2e>` below is that directory). The rules checked
here are `playwright-e2e`'s; a repo's own e2e conventions skill adds to them. The
quoted warnings are from playwright.dev, read for 1.65.

## 1. Read

Read each changed spec in full, not only its changed lines: a new test can break the
isolation of the one above it. Start with the greps (in quick mode, over the changed
files only), and look at every hit: a hit is a place to look, not yet a finding.

```sh
grep -rnE "waitForTimeout|waitForNavigation|networkidle|waitForSelector|\.pause\(|force: true" <e2e>
grep -rnE "\.only\(|\.skip\(|\.fixme\(|describe\.serial|mode: ['\"]serial" <e2e>
grep -rnE 'page\.\$|\$\$\(|elementHandle|\.first\(\)|\.last\(\)|\.nth\(' <e2e>
grep -rnE "expect\(await .*\.(isVisible|isEnabled|isChecked|count|getAttribute|textContent|innerText)\(" <e2e>
grep -rnE "page\.(locator|getBy|mouse|keyboard|evaluate)" <e2e> --include='*.spec.*'
grep -rnE "toPass\(\)|exclude\(|disableRules\(" <e2e>
grep -rnE "press\(.*['\"](Home|End)['\"]|fonts\.(check|load)\(" <e2e>
```

The third pattern is in single quotes on purpose: inside double quotes the shell
turns `\$` into a bare `$`, an end-of-line anchor, and its `page.$` and `$$(` parts
never match (they didn't, in the skill this came from, until a review caught it).

**Waiting and races**

- A hard or discouraged wait (first grep). "Never wait for timeout in production.
  Tests that wait for time are inherently flaky."
- **A non-retrying read straight after an action:** `expect(await page.something())`
  or a value read through `evaluate`, with no poll before it. It passes when the
  machine is fast. The first read after an action is a web-first assertion or
  `expect.poll`; after that, a plain read of a value that isn't page state is fine.
- **A value read before the app has published it:** a size, a scale, or a count
  taken as soon as an element is visible. Wait for the thing the value depends on.
- A gesture that starts with a raw `page.mouse` call, and `toPass()` with no timeout
  where the config sets none (both in `playwright-e2e`, **Assertions and waiting**).
- A missing `await` on a Playwright call or on `expect(locator)`. A type-check
  doesn't catch a floating promise unless lint has a rule for it, so read for it.
- An event waited for **after** the action that fires it (`waitForEvent('download')`,
  `'filechooser'`, `'popup'`): start waiting first, without `await`, then act.

**Locators**

- A locator below the first two tiers of `playwright-e2e`'s **Locators** list needs a
  reason: a test id needs the `data-testid` in the component, CSS needs a comment.
  No utility classes, no XPath.
- `.first()`, `.last()`, `.nth()`: "not recommended because when your page changes,
  Playwright may click on an element you did not intend". Narrow by name or chaining.
- A name that is a substring of another, without `exact: true`.
- A page-wide `alert`, `status`, or `img` locator: scope it to its region.
- A locator, `evaluate`, `mouse`, or `keyboard` call in a spec file (fifth grep): it
  belongs in a page object.
- **What breaks when real content arrives?** A locator a new element would make
  ambiguous, and a loop or filter over elements that could yield none without
  anything failing.

**Assertions**

- A test with no assertion on the thing its title names, or whose only assertion
  would hold on a page that did nothing (the element is visible; a count unchanged;
  an empty text or a zero count asserted before the work could run), or a save in
  the browser proved by `page.reload()` (playwright-e2e's `cases-and-traps.md` at
  that skill's base directory, **Waiting and saving**).
- A tolerance wide enough to accept the bug, or `toBeGreaterThan(0)` where the value
  is known.
- An input that can't show the change (`<this skill's base directory>/quick-checklist.md`, **Every test**).
- A font checked with `fonts.check()` or `fonts.load()`, which pass for a missing weight,
  and a caret moved with `Home` or `End` (last grep; both in `playwright-e2e`).
- An `if`, `try`, or early `return` in a test body, which can skip the assertion.
- Literals copied from the app (sizes, labels, kinds) instead of derived from its
  source, its data files, or its types.

**Isolation**

- State carried from one test to the next: a module-level variable, a `beforeAll`
  that sets up the page, serial mode ("Using serial is not recommended").
- Clipboard, storage, or a file a test reads but didn't write itself.
- A test that needs a window size or app state it didn't set up.

**Config and CI** (when the Playwright config, env files, scripts, or the workflow
changed)

- `reuseExistingServer` still `false`, and the server still the built app.
- `forbidOnly`, `retries`, `failOnFlakyTests`, the worker count, and a trace mode
  still set for CI. `trace: 'on'` is "performance heavy": not in the config.
- `testMatch` still limits Playwright to spec files, and the unit runner still
  excludes the e2e directory.
- Anything built only for tests (a hook, a state reader, a flag) is still absent
  from the real build: run the check the repo has for it.
- The CI job still installs the browser on each run, runs the repo's own script, and
  uploads the report when the tests failed.
- In the config, a new permission, a raised timeout, or a new retry count has its
  reason in the PR (in a spec, a retry or a longer timeout is a finding).
  A longer timeout is rarely the fix for a slow assertion.

**Accessibility and screenshots**

- An accessibility scan runs after an assertion that the state it means to scan is on
  screen: scan results describe the page at that instant.
- `exclude()` or `disableRules()` added to get green: fix the markup, or it's the
  user's decision, named in the PR. Excluding a surface drawn in pixels, with the
  reason in the spec, is `playwright-e2e`'s own advice (`non-dom-surfaces.md` at that skill's base directory).
- A screenshot baseline committed from one platform for a suite that runs on
  another; a pixel tolerance with no measured reason.

**A protection the suite switches off has no test.** E2E often runs with rate limits,
email sending, or captchas turned off so tests can run in parallel. Then nothing
notices when the protection is missing altogether: in one repo, sign-in through
server-side calls skipped the auth library's rate limits entirely (they applied only
in its HTTP layer), and e2e couldn't see it. For each thing the e2e setup disables,
look for one test that runs with it **on** and expects the refusal (N+1 attempts,
then a 429). None is a finding.

## 2. Run: once, repeated, as CI runs it, and shuffled

With the profile's **Test → E2E** command, or `npx playwright test` where the profile
says that is the command:

```sh
<e2e command>                             # everything; read the counts
<e2e command> --repeat-each 10            # the new and changed specs at least
CI=1 <e2e command>                        # forbidOnly, retries, failOnFlakyTests, CI workers
<e2e command> --workers 1 --shuffle       # order dependence (Playwright 1.64 and later)
```

- A package script may need `--` before the flags, and may not pass them on at all:
  check that `--repeat-each 2` really runs each spec twice before trusting ten.
- A run that finishes in a second or two with a build in it means the build or the
  server step didn't run.
- Any failure in the repeat is a finding, even one in a hundred. Diagnose it with
  `playwright-debug`. Never "fix" it with a wait, a retry, or a looser assertion.
- "flaky" in the CI-mode run is a failure.
- `--shuffle` reorders files, and the tests inside a file only in parallel mode (its
  help text). Order dependence inside one file needs `fullyParallel`, or each test
  run alone (`-g "<title>"`).

## 3. Can each new spec fail?

Section 2 of the SKILL.md, for every new or changed spec: break the behavior its
title names in the app, and confirm **that** spec fails. Two things e2e adds:

- A mutation that fails only a different spec than expected doesn't count as that
  spec's kill (`mutation.md`, **What a kill means**), and is worth a line: the
  titles may be misleading.
- If the suite serves a build, a mutation needs the rebuild, or the spec passes
  against the old one and looks vacuous. The run rebuilds only when the e2e command
  or the config's `webServer` command builds: a serve-only command doesn't, and
  neither does a server left running. Check once with a mutation that must fail.

## 4. Map: flows with no spec

List the user flows the branch adds or changes, from the diff of the app's source
and the plan item's acceptance checks, and name the spec that covers each. A flow is
something a person does and sees: "paste replaces the selected image", not "the
paste hook runs". `playwright-e2e`'s **Which flows get a spec** has the test for
each one; apply it here to what was built.

- For each flow with no spec, say which: it needs one, or a unit test already covers
  it (name the test).
- Check the other direction too: a spec whose flow no longer exists.
- For a wide map, `kit-agents:coverage-assessor` (if it's enabled) can do the
  reading. It can't run git: point it at a saved diff. Verify what it reports
  (`kit-agents:delegate` step 4).

## Report

Add these lines to the review's report (the quick report, or section 6's):

```markdown
- E2E read: <n> findings (<list, or "none">), Playwright <version>
- E2E runs: <passed>/<total>; repeat-each 10: <passed>/<total>; CI mode: <result>; shuffled: <result>
- E2E flows: <n> covered by specs, <n> by unit tests, <n> uncovered (<list>)
```

Quick mode reports the first line only, and says the runs and the map weren't done.
A spec that can't fail, a hard wait or another race, shared state, a focused test,
a loosened gate, or a
flow with neither a spec nor a unit test (the checklist's "changed behavior with no
test") is a blocker. A fragile locator, a copied literal, or a flow a unit test
covers but that still wants a spec is a should-fix.
