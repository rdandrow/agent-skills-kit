# Quick test review: checklist

Read by `review-tests`' quick mode. Each item is something reading the diff can find,
without running mutations. A finding names the file and line, the rule, why it
matters, and the fix. Severity:

- **blocker**: the test can't do its job, or will break CI or another test (a test
  left focused or skipped, no assertion, a hard wait, a new behavior with no test).
- **should fix**: the test works but is weaker or more brittle than it needs to be.
- **nit**: naming, placement, style the repo's lint doesn't cover.

## Every level

- **Changed behavior with no test.** Each source change in the diff that alters what
  the code does (a new branch, a new field, a fixed bug, a removed check) has a test
  that would fail without it. Map them with `kit-agents:coverage-assessor` (if it's
  enabled): give it the diff, ask for each behavior change as covered, partly
  covered, or untested. Verify its "untested" rows yourself before reporting them.
- **Left focused, skipped, or paused:** `.only`, `fit`, `fdescribe`, `it.skip`,
  `test.skip`, `xit`, `describe.skip`, `@skip`, `markTestSkipped`, `pytest.mark.skip`
  without a reason and a tracking note, `page.pause()`, `debugger`.
- **No real assertion:** a test with no `expect`/`assert`, or one that only checks a
  status code, that something "renders", or that a prop exists, with nothing about
  content or side effects (`review-tests` section 1 lists the patterns).
- **An expectation edited to match new output.** A changed assertion in the diff with
  no matching change in what the product should do is the test being taught the bug.
  Ask what the intended behavior is.
- **Mocking the thing under test**, or a mock of the database where the repo tests
  against a real one (`kit-testing:db-integration-tests`, if it's enabled).
- **Hardcoded expectations** that should come from the source: titles, counts, URLs,
  prices, the seed data's values.
- **Snapshot files** changed in the same diff: each changed snapshot needs a reason in
  the diff (an intended UI or output change). A regenerated snapshot proves nothing.
- **Time and randomness:** `Date.now()`, `new Date()`, `Math.random()`, the current
  time zone, or ordering of unordered results, read without a fixed clock, seed, or
  sort.
- **A test name that doesn't match what it asserts.**
- **Debug leftovers:** `console.log`, `print`, `dd()`, `dump()` in tests.
- **A deleted or skipped test** without its replacement in the diff (full mode's
  section 3 maps coverage through deletions; here, flag it).

## End-to-end (Playwright), from `kit-testing:playwright-e2e`

- **Hard waits:** `waitForTimeout`, `waitForSelector`, `waitForNavigation`,
  `networkidle`, sleeps. Web-first assertions wait for state.
- **`{ force: true }`**, and **retries** added to a spec or a describe block.
- **Locators:** position-based (`.first()`, `.nth()`), XPath, CSS or utility classes,
  text that will change; locators written in a spec instead of a page object; `alert`
  or `status` roles not scoped to `<main>`.
- **Awaited values in assertions:** `expect(await x.isVisible())`,
  `expect(await x.count())`, `expect(await x.getAttribute())` instead of the
  web-first form.
- **A missing `await`** on a Playwright call.
- **An image checked by `src` only**, not that it loaded.
- **Test data** typed into the spec where the repo derives it from the source.

## Integration against a database, from `kit-testing:db-integration-tests`

- **Shared state between tests**: one database for every test with no reset, or an
  order dependency.
- **A constraint tested by its message** instead of its error code.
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
anything in quick mode unless the user asks: report, then let them choose.
