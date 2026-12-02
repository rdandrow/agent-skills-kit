---
name: playwright-debug
description: Diagnose failing or flaky Playwright e2e tests. Read the failure, reproduce one test, use traces and the HTML report, check for flakiness with --repeat-each, and fix the root cause without adding hard waits, retries, or looser assertions. Use when the e2e suite fails, a test passes intermittently, or a locator times out.
---

Read **Test → E2E** in `.claude/project-profile.md`: it tells you whether the suite
runs against a dev server or a production build, and on which port. Also read **Run**
for known server quirks. A stale build or a
leftover server on that port is the first thing to rule out. If the profile is missing or those lines aren't filled in, use `kit-dev:project-profile` (if it's enabled) or ask the user. Don't guess.

## 1. Read the failure first

```sh
npx playwright test --reporter=line 2>&1 | tail -60
```

- Note the assertion, expected vs. received, and the locator in the
  `waiting for …` call log.
- A timeout or `toHaveCount(0)` on a locator usually means the selector no longer
  matches the markup. Check the served or built HTML directly (`curl -s <url>`, or
  grep the build output) before touching the test.
- `strict mode violation: … resolved to N elements` means the locator is ambiguous.
  Scope it, or add `exact: true`. Don't reach for `.first()`.

## 2. Reproduce just that test

```sh
npx playwright test <file>:<line>       # by line
npx playwright test -g "<title>"        # by title
lsof -nP -iTCP:<port> -sTCP:LISTEN      # is an old server still answering?
```

With `reuseExistingServer` on, Playwright adopts whatever is already on the port and
skips the build step, so tests silently run against stale output. One known case: a
leftover preview server made a test "pass" in under a second with no rebuild. Set
`reuseExistingServer: false` everywhere, not just in CI, so a busy port fails fast with
"… is already used". When that error appears, stop the server if you started it, or
ask the user before stopping it if you didn't.

## 3. Look at what the browser saw

```sh
npx playwright test <file>:<line> --trace on
```

The trace's DOM snapshots and action log tell you more than screenshots do. Don't set
`trace: 'on'` in the config, because it slows every run.

The viewers are for the user, not for an agent shell. `npx playwright show-report`
starts a server and never returns; `npx playwright show-trace <trace.zip>` opens a
viewer window; `--debug` and `--ui` are interactive. Suggest the user runs them
(`! npx playwright show-report`). `PW_TEST_HTML_REPORT_OPEN=never` doesn't change
that: it only stops the HTML reporter from opening the report by itself after a
failed `playwright test` run (checked on Playwright 1.65: `show-report` served and
blocked with it set). Set it for test runs if the config uses the HTML reporter. To
read a trace yourself, unzip it in the scratchpad: the `*.trace` and `*.network`
files are JSON lines (actions, errors, requests), next to the screenshots.

To look yourself, add a temporary
`await page.screenshot({ path: '<scratchpad>/x.png' })` to the failing test, run it,
Read the image, then remove the line.

## 4. Check for flakiness

```sh
npx playwright test <file>:<line> --repeat-each=20 --workers=4
```

If all 20 pass but it failed once in CI, suspect the environment first: CI slowness,
fonts, viewport, timezone, locale. If some runs fail, it's flaky, so find the race:

- A missing `await` (lint with `no-floating-promises` catches most of these).
- A non-retrying read (`all()`, `evaluateAll`, `getAttribute`, `isVisible`) used
  before the state settled. Switch to a web-first assertion or `expect.poll`.
- State shared between tests. Each test must navigate and set up for itself.
- Animation or transition timing. Prefer `reducedMotion: 'reduce'` in the config, or
  assert the final state.

## 5. Fix the cause, not the symptom

Never:

- add `waitForTimeout`, raise timeouts, or add retries to get it passing
- use `{ force: true }`
- loosen an assertion (`toBeTruthy()`, a broad regex) to dodge a real difference
- `test.skip` it without telling the user

If the **app** is wrong and the test is right, fix the app test-first
(`kit-dev:work-step` step 4, if it's enabled). The test just did its job.

## 6. Confirm

Re-run the single test, then the whole suite, then lint. If you touched a page object
or fixture, run every spec, since they share it. If this cost real time and the cause
was environmental, add a line to the profile's **Run → Quirks**.
