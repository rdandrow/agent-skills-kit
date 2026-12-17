---
name: playwright-debug
description: Diagnose failing or flaky Playwright e2e tests. Read the failure, reproduce one test, record a trace and read it from the command line, check for flakiness with --repeat-each, and fix the root cause without adding hard waits, retries, or looser assertions. Use when the e2e suite fails, a test passes intermittently, or a locator times out.
---

Read **Test → E2E** in `.claude/project-profile.md`: it tells you whether the suite
runs against a dev server or a production build, and on which port. Also read **Run**
for known server quirks. A stale build or a
leftover server on that port is the first thing to rule out. If the profile is missing or those lines aren't filled in, use `kit-dev:project-profile` (if it's enabled) or ask the user. Don't guess.

## 1. Read the failure first

```sh
npx playwright test --reporter=line 2>&1 | tail -60
```

- Read every count in the summary, not its last line: Playwright prints
  `N failed` and `N flaky` above `N passed` (1.65's source), and with a setup project
  a run whose every test failed still ends "1 passed" (the setup). A shorter tail, or
  another reporter's list of test names, can show only that line: in one repo four
  runs were read as passing this way. The line reporter lists each failed test under
  `N failed`, so with many failures that count is above the 60 lines too (with 80,
  only "1 passed" was left): then save the whole output and search it for the counts.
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
npx playwright test <file>:<line> --trace on        # writes trace.zip under the config's outputDir
npx playwright trace open test-results/<test-dir>/trace.zip
npx playwright trace actions --errors-only          # then: trace errors, trace console --errors-only, trace requests --failed
npx playwright trace close
```

The trace's action log, errors, console, and requests tell you more than screenshots
do. Don't set `trace: 'on'` in the config, because it slows every run.

- `playwright trace` reads a trace from the command line, with no viewer (checked on
  Playwright 1.65; `npx playwright trace --help` shows whether your version has it).
  `trace open` extracts into `.playwright-cli/` in the current directory: run
  `trace close` when done and delete that directory if it's left behind. Without the
  command, unzip the archive in the scratchpad (this session's scratchpad directory,
  or a `mktemp -d` if there isn't one, its printed path written into each command;
  `<scratchpad>` below means the same) and read
  its `*.trace` and `*.network` files, which are JSON lines.
- **The viewers are for the user's own terminal, not an agent shell.**
  `npx playwright show-report` starts a server and never returns;
  `npx playwright show-trace <trace.zip>` opens a viewer window; `--debug` and `--ui`
  are interactive. Tell the user the command instead of running it.
- **If a failed run prints "Serving HTML report" and never returns,** the HTML reporter
  opened its report. Rerun with `--reporter=line`, or set `PLAYWRIGHT_HTML_OPEN=never`
  (older name: `PW_TEST_HTML_REPORT_OPEN`). Neither variable affects `show-report`.
  Playwright 1.65 doesn't open the report by itself when stdin isn't a terminal or it
  detects a coding agent (read from its source); earlier versions are unverified.

To look yourself, add a temporary
`await page.screenshot({ path: '<scratchpad>/x.png' })` to the failing test, run it,
Read the image, then remove the line.

## 4. Check for flakiness

```sh
npx playwright test <file>:<line> --repeat-each=20 --workers=4
```

If all 20 pass but it failed once in CI, suspect the environment first: CI slowness,
fonts, viewport, timezone, locale, and keys that act differently per platform (`Home`
and `End` in a text field: `playwright-e2e`, **Specs**). For a timeout, time the
app's own path before calling it CI slowness: put timing marks around each await the
test waits on. In one repo Chromium's `canvas.toBlob` took 6.7 seconds about one time
in twenty (it can encode in idle time), a stall a person would meet too; encoding
with `toDataURL` removed it. A flaky test can also be a real bug that
`--repeat-each` shows only once the spec waits properly. If some runs fail, it's flaky, so find the race:

- A missing `await` (lint with `no-floating-promises` catches most of these).
- A non-retrying read (`all()`, `evaluateAll`, `getAttribute`, `isVisible`) used
  before the state settled. Switch to a web-first assertion or `expect.poll`.
- State shared between tests. Each test must navigate and set up for itself.
  `--shuffle` (Playwright 1.64 and later) finds a file that needs another to run
  first; it reorders the tests inside a file only in parallel mode (its help text).
- A gesture that starts with a raw `page.mouse` call: nothing waited for its target
  (`playwright-e2e`, **Assertions and waiting**).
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
