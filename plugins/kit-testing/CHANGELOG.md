# Changelog: kit-testing

What changed in each version for a repo that uses this plugin, newest first, and what
that repo has to do, if anything. A version is released when it reaches `main` (the date is its tag's, in UTC); its
tag is `kit-testing--v<version>`. Versions before 0.4.0 are in the tags and the git history.

## 1.0.0 (2026-12-22)

The first stable version. Nothing changed since 0.8.1 and nothing breaks: the number
now promises what the kit's README says under **Compatibility**.

Nothing to do.

## 0.8.1 (2026-12-22)

- `review-tests`' `mutate.sh`: the check for its own error line reads the log's last line
  without a pipe, which ShellCheck 0.12.0 warns about (SC2337). It behaves the same.

Nothing to do.

## 0.8.0 (2026-12-17)

`review-tests`' `mutate.sh` gives each mutation's test a time limit, so a mutant that
loops forever no longer hangs the run with its file left broken.

- The limit is ten times the test command's unmutated run, and at least 60 seconds;
  `MUTATE_TIMEOUT=<seconds>` sets it (`0`: none). The run prints the limit it uses.
- A test that runs out of time is stopped with its whole process group (TERM, then
  KILL for what is left two seconds later), the file is
  restored, and its row says `timed out`: not a survivor, but a log to read. The exit
  code is 0 when nothing survived, timed-out rows included.
- Under the limit, Ctrl-C, a TERM, or a HUP (a closed terminal) now stops a hanging test and restores
  the file at once, instead of waiting for the test to exit (under `nohup`, a hangup
  is still ignored).
- Every run of a test command (the unmutated one, each mutation's, and the one after
  the restores) goes through the same wrapper, with stdin from `/dev/null`, so a test
  runs the same way each time.

**Check your spec's test commands:** every run now has its stdin from `/dev/null`, so a
command that reads standard input gets nothing, and under the limit it runs in a session
of its own with no controlling terminal, so one that opens `/dev/tty` gets an error
(`MUTATE_TIMEOUT=0` keeps the terminal, but stdin is still `/dev/null`). Commands that
do neither need nothing.

The limit needs `perl`, which macOS and most Linux systems have. Without it, or with a
perl that can't load its `POSIX` module, the run goes ahead as before, with no limit, and
says so in a warning: a mutant that hangs then hangs the run, so install perl if your tests
can loop. If you set `MUTATE_TIMEOUT` above 0 and there is no working perl, the script
refuses to start, since it can't do what you asked. The note about `timed out` rows is
now on stdout, under the table, instead of stderr.

## 0.7.4 (2026-12-17)

Lessons from the repos that use the kit, all in the files `review-tests` and
`playwright-e2e` already read, and in `playwright-debug`. Nothing to do.

- `review-tests`' quick checklist: literals for locale-formatted text, Shift+digit
  shortcuts tested with the unshifted `key`, a faked `setTimeout` with a real
  `clearTimeout`, a sorted list holding an asymmetric matcher, cases taken from the
  thing they check, a refusal case that may fail for an earlier case's reason,
  permission checks run as root, focus lost when a control removes itself, and
  tests that run the whole check inside themselves.
- `review-tests`' mutation notes: a kill counts only when the test it was written
  for fails for its reason, and a test plan's "all killed" lists the mutations; a
  survivor that holds only by today's value, import-time set-up, a check only the
  real download reaches, and why axe-core's 1:1 contrast doesn't prove a scan. Its
  mutation table gains rules kept in data files.
- `review-tests`' untrusted-input checks: secrets percent-encoded, metadata text
  redaction can't see, structured text that stops parsing, and a new part on user
  text echoed in errors and logs.
- `playwright-e2e`'s cases: a hidden element that scrolls the whole page, "nothing is
  shown" assertions that pass at once, proving a save in the browser in a new tab
  rather than a reload, `getByText`'s substring match, and Electron calls covered end
  to end;
  `review-tests`' e2e review checks for the "nothing is shown" assertion and the
  browser save proved by a reload.
- `playwright-debug`: read a run's result from its markers and counts (a setup
  project's "1 passed"), and time the app's own path before blaming the CI runner.

## 0.7.3 (2026-12-17)

- `review-tests` and `playwright-e2e` point to each file next to them by its path from
  the skill's base directory, and say to open the ones to read with Read rather than search
  for them, the wording that stopped `review-tests` missing `mutation.md`.
  `db-integration-tests` says `mutate.sh` is at `review-tests`' base directory. Nothing to do.

## 0.7.2 (2026-12-15)

- `review-tests` flags tests for a hand-written check of a format a real tool
  parses (YAML, a URL, a date) that try only hand-picked strings: the same inputs
  should go through the real tool, and what each returns be compared.
- Its mutation notes say to check that a test command narrowed by a test's name ran
  that test, by its name in the output. Jest 30, Vitest 5, and Node 26's test runner exit 0
  when the pattern matches nothing (Node's even counts the file as one passing test),
  and every mutation then reads as survived.
- The second pointer to `mutation.md` says where the file is.

Nothing to do.

## 0.7.1 (2026-12-14)

- `review-tests`: its Audit scope is an audit of a test suite. A PR audit
  (`kit-dev:audit-pr`, new in kit-dev 1.11.0) reviews the branch in Branch scope,
  and runs the mutation tool only when you ask. Nothing to do.

## 0.7.0 (2026-12-13)

- `review-tests` reads a new `untrusted-input.md` when the change handles text a user
  or another system supplies (redaction, parsing, export), checks that a test of
  something blocked asserts what blocked it, and runs a repeat loop's command once
  before looping.
- `mutation.md`: don't mutate a working tree a review or a baseline is reading; what a
  survivor means (does the mutated code run on the test's path; "must not happen"
  tests); timeouts count as detected in Stryker and Infection; declarations show as
  uncovered; a mutation report in CI.
- `playwright-e2e` reads a new `cases-and-traps.md` for responsive images, the narrow
  viewport, switched views, form groups, the user agent, files a test creates, and
  Electron; `non-dom-surfaces.md` opens a page per color scheme.

Nothing to do.

## 0.6.1 (2026-12-13)

- `db-integration-tests`' description is now strict YAML (it had an unquoted `: `,
  which a strict parser such as Ruby's refuses), with the same triggers.
- `playwright-debug` says where to unzip a trace when a session has no scratchpad
  (a `mktemp -d`).

Nothing to do.

## 0.6.0 (2026-12-12)

- `review-tests` has a new section in `mutation.md` for running a mutation tool
  (Stryker, Infection, `pest --mutate`, mutmut): scope it to what the branch changed
  and check the report kept that scope; tell a missing test from an equivalent
  mutant; and treat a 100% score as proof that the tests can fail, not that they
  expect the right thing. Each file's tests are checked against where its behavior is
  written down, even when only mutation testing was asked for. The tool is run only
  when the user or the plan asks for mutation testing, or for an audit: a branch
  review doesn't run it just because the profile names one. The section also applies
  to a report you hand over.
- After `mutate.sh`, run yourself any build that no test command in the spec runs,
  before trusting its output.

Nothing to do.

## 0.5.5 (2026-12-12)

- `review-tests` doesn't flag a row of an authorization table that says a route is
  public on purpose, and its negative cases include the same role in another tenant,
  to agree with `kit-dev:work-step`'s `server-boundaries.md`.

Nothing to do.

## 0.5.4 (2026-12-09)

- `playwright-e2e` and `review-tests` say that the files they send an agent to are in
  the skill's own directory, not the repo: some looked in the repo, found nothing, and
  went on without them. Nothing to do.

## 0.5.3 (2026-12-09)

- `playwright-e2e`: don't move a text field's caret with `Home` or `End` (on macOS they
  don't move it in Firefox or WebKit); use `fill`, or `selectText()` then `ArrowRight`.
  Assert that a font weight loaded by reading the loaded faces: `document.fonts.check()`
  and `load()` succeed for a missing weight. `non-dom-surfaces.md` gains **Fonts**: a
  canvas doesn't redraw when a font arrives, so draw after it loads.
- `review-tests` looks for both in an e2e review, and `playwright-debug` lists
  platform-specific keys among the environment causes.
  Nothing to do.

## 0.5.2 (2026-12-09)

- `review-tests` says what `$SCRATCH` is when the session has no scratchpad: a
  `mktemp -d`, its path written into each command, since a shell variable doesn't
  outlive one. It must never be empty: its paths would start at the filesystem root.
  Nothing to do.

## 0.5.1 (2026-12-09)

- `review-tests`: how to run mutations (`mutate.sh`, reading its kills, and the
  manual procedure) moved, unchanged, to `mutation.md` next to the skill, which step 2
  now points to. The rules that matter most stay in step 2 as well: restore from a
  backup, never `git checkout -- <file>`, and rerun on the restored code. This makes
  room in the skill for later lessons. Nothing to do.

## 0.5.0 (2026-12-08)

- `review-tests` reads a new file, `e2e-review.md`, when the tests under review are
  Playwright specs: a longer reading list with greps, the runs (repeated, as CI runs
  it, shuffled), and a map of user flows to specs. Its report gains three lines
  (which is why this is a minor version).
- `playwright-e2e` has a new section, **Which flows get a spec**, and a new file,
  `non-dom-surfaces.md`, for testing something drawn in pixels (a canvas, WebGL, a
  game): a test-only state reader kept out of the real build, helpers that take the
  app's own coordinates, and tolerances of one screen pixel. The skill also says to
  wait for an event before the action that fires it, to keep the e2e directory out
  of the unit runner, and when an accessibility scan may run.
- If your repo has a local skill that does either job, keep what is yours in it (your
  paths, one drawing library's behavior) and drop what these files now say.

## 0.4.4 (2026-12-08)

- `playwright-e2e`: in CI, `failOnFlakyTests`, and one worker on a hosted runner; type-check e2e code
  against the app's own types; assign page-object fields in the constructor body
  (a Playwright 1.65 breaking change); give `toPass` a timeout; start a coordinate
  gesture with a locator action, since raw mouse and keyboard calls wait for
  nothing; pick test input that can show the change; a terse reporter for readable
  counts; and a new section on dropped files, the clipboard, and per-platform
  screenshot baselines.
- `review-tests`: the quick checklist flags an input that can't show the change,
  something a test started and left pending, a gesture that starts with a raw mouse
  call, and `toPass()` with no timeout. Full mode names Playwright's `--shuffle`.
- `playwright-debug`: two more causes of a flaky test (order dependence that
  `--shuffle` finds, and a gesture that starts with a raw mouse call).
- Nothing to do.

## 0.4.3 (2026-12-07)

- Added this changelog. Nothing to do.

## 0.4.2 (2026-12-07)

- Shorter descriptions for `review-tests` and `db-integration-tests`, with the same trigger phrases. Nothing to do.

## 0.4.1 (2026-12-07)

- `review-tests` names the diff's base by a rule (after a fetch, whichever of the base branch's remote-tracking ref and its local branch leaves the fewest commits before `HEAD`), and lists the base's tests from the commit the branch forked from, not the base's tip. Tests merged since the fork used to look removed.
- Nothing to do.

## 0.4.0 (2026-12-05)

- `mutate.sh` takes an optional fifth field in a spec line, a match number, for an old text that occurs more than once, and writes a `summary.tsv` beside its logs. Existing four-field specs work unchanged.
