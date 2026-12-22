# Changelog: kit-ci

What changed in each version for a repo that uses this plugin, newest first, and what
that repo has to do, if anything. A version is released when it reaches `main` (the date is its tag's, in UTC); its
tag is `kit-ci--v<version>`. Versions before 0.3.0 are in the tags and the git history.

## 1.0.0 (2026-12-22)

The first stable version. Nothing changed since 0.5.6 and nothing breaks: the number
now promises what the kit's README says under **Compatibility**.

Nothing to do.

## 0.5.6 (2026-12-21)

- `watch-pr-ci`: on a PR that isn't yours to describe (a bot's, or one you audit), CI's
  results, and a rerun after a runner problem, go in the triage comment or audit report,
  not the PR's body.
- `watch-pr-ci` says which rerun needs no go-ahead: one per run, after an infrastructure
  failure, on your own PR. Any other rerun (on a bot's, an audited, or another person's
  PR, a second one, a flaky or real failure) and any `gh workflow run` wait for the
  user's go-ahead. `ci-github-actions` points to it beside
  `gh run rerun`, and says to ask first beside `gh workflow run`.
- `dependency-upgrades`: the triage comment records CI's result on the head, naming a
  job that didn't run, and a browser comparison's screenshot links; "green checks"
  doesn't cover a job cancelled or still queued. After a Dependabot rebase, CI on the
  new head is recorded in a new comment.

Nothing to do.

## 0.5.5 (2026-12-21)

- `watch-pr-ci`: the PR's CI line names each job that didn't run to a result (cancelled, timed out waiting, still queued) as "not run", whether or not it's a required check, and never says "green" over one. A job skipped by its own `if:` isn't one; a job skipped because one it needs failed is.
- `watch-pr-ci`: a job no runner took shows as `cancelled` with 0 steps, in a run that ends as `failure` (the skill said `cancelled`); the annotation's wording is there too.
- `ci-github-actions`: before creating a required-checks ruleset, read each check's
  exact name and app id from a recent PR head's check runs (every page), pin the check to
  that app (`integration_id`), set `allowed_merge_methods`, and match the owner's
  other repos' ruleset when there is one.

Nothing to do. A ruleset made from the older template still works; it accepts a
status of the same name from any app.

## 0.5.4 (2026-12-20)

- `ci-github-actions`: pin a Dockerfile's base image by tag and digest, and add
  Dependabot's `docker` ecosystem for its directory. A test that needs a heavy tool
  skips only off CI, and a local skip or "not installed" warning isn't a pass. Docker
  Hub's pull limit for image builds off CI. Locale-formatted literals and timing marks
  in "passes locally, fails in CI".
- `watch-pr-ci`: read each job's result, not only the run's (a job cancelled while it
  waited for a runner ends the run as cancelled without having run: the Infrastructure
  row reruns it once, by its id, unless a newer run, another job's failure, or a
  person is what cancelled it);
  with no run because the PR conflicts, fetch and merge `<remote>/<base>`, or for a
  Dependabot PR comment `@dependabot rebase`.
- `dependency-upgrades` points to the base-image rule. Nothing to do.

## 0.5.3 (2026-12-17)

- `dependency-upgrades` and `quality-gates` say to open `kit-dev:work-step`'s
  `commits.md` at that skill's base directory with Read, not by searching. Nothing to do.

## 0.5.2 (2026-12-13)

- `quality-gates` and `dependency-upgrades` point to `kit-dev:work-step`'s `commits.md` for the formatting-only rules, which moved there from its step 7.

Nothing to do.

## 0.5.1 (2026-12-13)

- The descriptions of `ci-github-actions`, `lighthouse-ci`, and `watch-pr-ci` are now
  strict YAML (each had an unquoted `: `, which a strict parser such as Ruby's
  refuses), with the same triggers.
- `quality-gates` says where scratch configs go when a session has no scratchpad
  (a `mktemp -d`).

Nothing to do.

## 0.5.0 (2026-12-13)

- `ci-github-actions`: the step that writes the job summary runs when tests fail too
  (`if: ${{ !cancelled() }}`) and says so when its report file is missing, and the
  agent checks that the test tool writes its report on a failed run (Vitest's
  coverage doesn't unless `coverage.reportOnFailure` is on).

Nothing to do. A workflow whose summary step skips failed runs is worth fixing the
next time it's touched.

## 0.4.0 (2026-12-11)

- `watch-pr-ci`: when an ask rule makes Claude Code prompt before a fix push within
  the loop's limits, that prompt is the go-ahead, with no chat question as well (as
  in `kit-dev:work-step`). A deliberately breaking `TEMP:` commit, to prove a gate
  can go red, still needs a go-ahead in chat.

Nothing to do.

## 0.3.6 (2026-12-09)

- `watch-pr-ci`: run the local baseline before committing a fix, not after. An approval
  to push covers fixes for the PR's checks and merging its base, not other later edits.
  If the repo's settings ask before a push or a PR edit, the loop waits there, and the
  skill tells you so first. Nothing to do.

## 0.3.5 (2026-12-09)

- `ci-github-actions`, `dependency-upgrades`, `lighthouse-ci`, `watch-pr-ci`: when
  `$SCRATCH` falls back to a `mktemp -d`, its path is written into each command, since a
  shell variable doesn't outlive one (an empty `$SCRATCH` puts its paths at the
  filesystem root). Nothing to do.

## 0.3.4 (2026-12-08)

- `ci-github-actions`: names Playwright's `failOnFlakyTests`, which fails a run in
  which a test passed only on a retry. Nothing to do.

## 0.3.3 (2026-12-07)

- `ci-github-actions`, `lighthouse-ci`, and `watch-pr-ci` now say what `$SCRATCH` is in their commands (the session's scratchpad directory, or a `mktemp -d`), as `dependency-upgrades` did. Nothing to do.

## 0.3.2 (2026-12-07)

- Added this changelog. Nothing to do.

## 0.3.1 (2026-12-07)

- Shorter descriptions for all five skills, with the same trigger phrases. Nothing to do.

## 0.3.0 (2026-12-05)

- New skill: `quality-gates`, for adopting or tightening a linter, type checker, or formatter without blocking the repo on old code or weakening the gate. Nothing to do.
