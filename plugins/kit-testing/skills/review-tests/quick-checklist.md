# Quick test review: checklist

Read by `review-tests`' quick mode. Each item is something reading the diff can find,
without running mutations. A finding names the file and line, the rule, why it
matters, and the fix. Severity:

- **blocker**: the test can't do its job, or will break CI or another test (a test
  left focused or skipped, no assertion, a hard wait, a new behavior with no test).
- **should fix**: the test works but is weaker or more brittle than it needs to be.
- **nit**: naming, placement, style the repo's lint doesn't cover.

## Every test

- **Changed behavior with no test.** Each source change in the diff that alters what
  the code does (a new branch, a new field, a fixed bug, a removed check) has a test
  that would fail without it. Map them with `kit-agents:coverage-assessor` (if it's
  enabled): it can't run git, so point it at the diff file you saved in step 1, and
  ask for each behavior change as covered, partly covered, or untested. Verify every
  row you report, covered ones included, by opening the test it names
  (`kit-agents:delegate` step 4, if it's enabled): a behavior wrongly called covered
  is the costly miss.
- **Left focused or paused:** `.only`, `fit`, `fdescribe`, `page.pause()`,
  `debugger`. Always a blocker.
- **Skipped:** `it.skip`, `test.skip`, `xit`, `describe.skip`, `@skip`,
  `markTestSkipped`, `pytest.mark.skip`. A blocker unless the skip itself says why and
  where it's tracked (`test.skip('flaky on CI, #123')`); then a should-fix, so it
  isn't forgotten.
- **No real assertion:** a test with no `expect`/`assert`, or one that only checks a
  status code, that something "renders", or that a prop exists, with nothing about
  content or side effects (section 1 of the SKILL.md lists the patterns).
- **Authorization or security without a negative case:** a test asserting "everyone
  can" (other than a row saying a route is public on purpose), or a protected action
  tested only for the allowed user, with no guest, lower role, the same role in
  another tenant, or another user's resource. A blocker.
- **"For every input" checked with a few examples**, when the space is small enough
  to test whole or as a dense grid (section 1's contrast example). The same goes for
  a rule that must hold for every route or handler (a GET never writes, every admin
  route checks a policy, every state change is rate limited): one test that sweeps the
  route list catches the route a per-route test forgot. In one repo, a GET that wrote
  to the database caused a lockout no per-route test covered.
- **A hand-written check of a format a real tool parses** (YAML, a URL, a date),
  tested on hand-picked strings alone: section 1 says what its tests should do.
- **A no-op tested by comparing state.** For a state store (Zustand, Redux, Pinia),
  an action that should change nothing is tested with a `subscribe` spy that must not
  be called, not by checking that the state value is unchanged. A store can keep the
  same array while still handing out a new state object that notifies every
  subscriber (Zustand does for `set(() => ({}))`), and in one repo six no-op actions
  did so while `toBe(before)` passed.
- **An input that can't show the change.** A test that compares two things, or one
  thing across modes, with identical inputs (same-sized images, equal values, one
  item): every code path gives the same result, so it passes with the feature
  removed. In one repo an e2e spec about layout modes used two images of one size
  and passed with the layout code deleted. A should-fix here; full mode's mutation
  proves it.
- **Something the test started is still pending when it ends:** a file read, a
  timer, a request, an image load with nothing awaiting it. The callback can land
  after the next test's setup has reset shared state. In one repo a held image load
  from one test turned up in the next test's list on one run in two; awaiting it
  fixed it (0 failures in 15 repeats). One green run of a new async test file
  proves little: full mode's section 4 repeats it.
- **An expectation edited to match new output.** A changed assertion in the diff with
  no matching change in what the product should do is the test being taught the bug.
  Ask what the intended behavior is.
- **Mocking the thing under test**, or a mock of the database where the repo tests
  against a real one (`db-integration-tests`).
- **Hardcoded expectations** that should come from the source: titles, counts, URLs,
  prices, the seed data's values.
- **Snapshot files** added or changed in the same diff: each needs a reason in the
  diff (an intended UI or output change, or a spec it was checked against). A snapshot
  generated from the current output proves only that the output hasn't changed.
- **Time and randomness:** `Date.now()`, `new Date()`, `Math.random()`, the current
  time zone, or ordering of unordered results, read without a fixed clock, seed, or
  sort.
- **A literal for formatted text the code builds in the reader's locale** (a date
  "Apr 14, 2026", a time "12:05 PM", a number with separators): it passes only where
  the default locale is the one it was written in. Build the expected text with the
  same formatting options and an explicit time zone, and run new formatting tests once
  under another locale (`LC_ALL=de_DE.UTF-8 <single-test command>`). In one repo eight
  such tests failed under German; pinning the time zone alone had looked enough.
- **A keyboard shortcut with Shift and a digit or punctuation key, tested with
  `key` set to the unshifted character** (`{ key: '8', shiftKey: true }`). With Shift
  held, a browser's `key` is the shifted character (`*` for Shift+8 on a US layout,
  per the UI Events spec), so code comparing `key` with `'8'` never fires, while that
  test passes. Test with the pair a browser sends (`key: '*', code: 'Digit8'`), and
  read layout-independent keys from `code`. In a Playwright spec, `press('Shift+8')`
  sends that unshifted pair too: write `press('Shift+Digit8')`, which sends `*`
  (both tried with Playwright 1.65 in Chromium). In one repo three advertised shortcuts
  had never worked.
- **A faked timer cancelled by a real function.** A suite that fakes `setTimeout`
  but not `clearTimeout` can't test a cancelled timer: the real `clearTimeout` never
  cancels a fake one. Fake both, or neither.
- **An expected list that holds an asymmetric matcher, then sorted**
  (`[expect.stringMatching(/…/), 'b.txt'].sort()`): the matcher sorts by its own name
  (`StringMatching` in Vitest 5), not by the text it stands for, so the order stops
  matching the sorted actual list and the failure reads like a wrong file. Assert the
  matched item on its own, and compare the rest sorted.
- **Expected rules taken from the thing they check** (the limits in a schema, the
  checks in a config): remove a rule and its case leaves with it, so the test still
  passes. Deriving *what to cover* from the source is right (a new route or page gets
  tested; see **Hardcoded expectations** above); the rules the code must enforce need
  a list the test keeps itself, or at least a count. In one repo a test that walked
  the schemas for every limit passed with 26 of 31 limits removed; a pinned list made
  all 51 removals fail.
- **A refusal case that may be refused for an earlier case's reason.** When cases
  share set-up (a signed file, a key, a fixture), put an accepted case right before
  each refusal, so the refusal has one possible cause. In one repo a "revoked key"
  case passed on the unfixed script because the file was still signed by the previous
  case's wrong key.
- **Permissions and guardrails checked as root.** Root reads and writes what the user
  the software really runs as can't, so such a check passes for the wrong reason. Run
  it as the least-privileged user the product uses, and say which in the test. In one
  repo every check passed as root while the first session started as an ordinary user
  ran with no managed settings at all.
- **Focus after a control that removes itself.** A button that unmounts on its own
  press (a Keep that becomes a Redact, an Add that becomes a Remove) drops keyboard
  focus to the page body, and no behavior test notices. Assert focus on what the row
  offers next: `toHaveFocus()` in a component test, or `toBeFocused()` in a spec
  where the repo tests keyboard flows end to end. In one repo focus fell to the body after
  three such buttons.
- **A test that runs the repo's whole check inside itself** (a hook test that runs
  the checks in a throwaway clone) multiplies every slow test added later, and the
  copies run at once under the same names. A slow or resource-naming test added to
  such a repo needs that nested run's skip variable from the start. In one repo an
  image build test would have run seven times in one check, racing for one image name.
- **A test name that doesn't match what it asserts.**
- **Debug leftovers:** `console.log`, `print`, `dd()`, `dump()` in tests.
- **A deleted or skipped test** without its replacement in the diff (full mode's
  section 3 maps coverage through deletions; here, flag it).

## End-to-end (Playwright), from `playwright-e2e`

The short list. `e2e-review.md` (open it with Read at `<this skill's base directory>/e2e-review.md`, not by searching), part 1, is the long one, with
greps: go through it too when the diff holds e2e files.

- **Hard waits:** `waitForTimeout`, `waitForSelector`, `waitForNavigation`,
  `networkidle`, sleeps. Web-first assertions wait for state.
- **`{ force: true }`**, and **retries** added to a spec or a describe block.
- **Locators:** position-based (`.first()`, `.nth()`), XPath, utility-framework
  classes, CSS without a comment saying why no accessible locator works, text that
  future content could make ambiguous; locators written in a spec instead of a page
  object; `alert` or `status` roles not scoped (to `<main>` or the form).
- **Awaited values in assertions:** `expect(await x.isVisible())`,
  `expect(await x.count())`, `expect(await x.getAttribute())` instead of the
  web-first form.
- **A missing `await`** on a Playwright call.
- **A gesture that starts with a raw `page.mouse` call** (nothing waits for the
  target), and **`toPass()` with no `timeout`** where the config sets no
  `expect.toPass.timeout` (it retries until the test times out).
- **An image checked by `src` only**, not that it loaded.
- **Test data** typed into the spec where the repo derives it from the source.

## Integration against a database, from `db-integration-tests`

The skill's design is one throwaway database per run, shared by its tests, with
isolation from the data each test makes (not a reset or a rollback). So flag:

- **Tests that depend on each other's data:** table-wide counts or assertions about
  rows the test didn't create, fixed values on unique columns (no random suffix),
  multi-row reads with no `order by`, data every test takes from a shared seed, or an
  order dependency.
- **A constraint test that only checks that it throws**, or checks the message,
  instead of the engine's error code and the constraint name.
- **Throwaway databases or resources without the profile's prefix**, or without the
  cleanup the leak check relies on.

## Report

```markdown
## Quick test review (`review-tests` quick mode)
| Severity | Where | Rule | Why | Fix |
|---|---|---|---|---|
| blocker | `tests/e2e/cart.spec.ts:42` | hard wait | `waitForTimeout(500)` passes or fails by timing | `await expect(cart.total).toHaveText(…)` |

Changed behaviors: N covered, M partly, K untested (each untested one is a blocker above).
Not checked in quick mode: whether each test can fail (mutation), flakiness, coverage
through deletions. Run the full review before opening the PR.
```

List problems only, not things you checked and found fine; write "none" for a
severity with no findings. If you couldn't see the diff itself (only the files),
say so: an edited expectation looks like any other expectation without it. Don't fix
anything unless the user asks, or unless the skill that ran quick mode on its own
work says to (SKILL.md, quick mode step 4).
