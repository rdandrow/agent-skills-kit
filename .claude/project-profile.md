# Project profile

<!--
The kit's own profile: this repo uses its published plugins (kit-dev, kit-ci) to
manage itself. Facts about THIS repo only; rules for writing kit skills live in
CLAUDE.md.
-->

## Stack

A Claude Code plugin marketplace: Markdown skills, JSON manifests, and Bash scripts.
No app, no build. `package.json` exists only to pin the Claude Code CLI used for plugin
validation.

- **Published formats:** the Kit candidates line, which consuming repos write: its one
  copy is the comment in `plugins/kit-dev/skills/project-profile/kit-candidates-template.md`,
  `scripts/kit-candidates.sh` parses it (its cases are in
  `scripts/tests/harvest-scan.test.sh`), and the scripts CLAUDE.md's **Layout** names
  compare a repo's copy of the comment with it. No version number: a new form is a minor
  release, and a change to what an existing line means is a major one (CLAUDE.md,
  **Releasing**)

## Run

- **Start:** n/a (nothing to serve)
- **Ready check:** n/a
- **Port:** n/a
- **Status / stop:** n/a
- **Services:** n/a
- **Production build:** n/a
- **Images:** n/a
- **Worktree setup:** `scripts/kit-worktree.sh <dir> <branch> [<start>]` (or
  `<dir> --detach <commit>`), with `<dir>` a new directory under the scratchpad: it
  fetches, adds the worktree (a new branch from `origin/main`, untracked; a branch only origin
  has, at origin's commit and tracking it), and runs
  `npm ci` (the pinned CLI, for the evals and
  `claude plugin validate`). A worktree that already exists (one an audit made with
  `git worktree add`) needs only `npm ci` in it: the script refuses a directory with
  files in it. `check.sh`, the pre-push hook, and the evals need nothing
  gitignored copied in: from a linked worktree `scan-terms.sh` reads the main clone's
  `.forbidden-terms`, and the eval stamps and the review rounds are in the shared git directory. The
  harvest scripts (scan, cleanup, sync) read their local files from the checkout
  they run in: run those from the main clone
- **Quirks:** to try plugin changes in a consuming repo before release, run
  `/plugin marketplace add ~/code/agent-skills-kit` there, then `/reload-plugins`.

## Test

- **Baseline (all gates):** `scripts/check.sh` (fetch `origin/main` first, for the
  version-bump check). `scripts/check.sh --fast` is the same without the script
  tests, in seconds: the pre-commit hook runs it, and it isn't the baseline. Locally it skips ShellCheck, `actionlint`, `claude`, or `jq` with a warning if
  they're missing; with `CI=1` a missing tool is an error.
  Where ShellCheck is missing, a scratchpad venv works
  (`python3 -m venv <dir> && <dir>/bin/pip install shellcheck-py`, with its `bin` on
  `PATH`).
- **Unit / one test:** `scripts/tests/run.sh` (the scripts' tests; `check.sh` runs
  it), or `scripts/tests/run.sh <name>` for one file, such as `pre-push` (a name no file has
  exactly takes every file whose name contains it), and
  `scripts/tests/run.sh <name> --case '<glob>'` for the cases of it whose names
  match. To test a
  deliberately broken copy: `scripts/tests/prove.sh <spec>` (see the
  `kit-script-review` skill).
- **Scoped runs:** n/a (one package)
- **E2E:** n/a
- **Types / lint / format:** ShellCheck, and `actionlint` on the workflow, through `scripts/check.sh`
- **Generated code:** n/a
- **Evals:** `scripts/run-evals.sh <plugin>` before releasing that plugin (not for a
  version that changes only its `CHANGELOG.md` and `plugin.json`), and
  `scripts/run-evals.sh cross-plugin` before releasing a change to any skill's
  description (real model runs, about a quarter a case, about fifteen dollars for
  every suite; not part of the baseline or CI), and every suite when the pinned CLI
  is bumped (**Dependencies**). `scripts/run-evals.sh --unstamped` runs every suite
  the branch changed that has no passing run on record, with one summary (from a
  checkout of that branch with nothing uncommitted: it reads the checkout it runs in). `sonnet` judges the cases with an `llm` grader
  (`KIT_EVAL_JUDGE_MODEL`). A full passing run with the default model and judge leaves a stamp,
  and the pre-push hook warns about a pushed suite that changed and has none.
- **Mutation testing:** plant the failure the check claims to catch (a machine path,
  a project name, a bad manifest, an unquoted variable) in a scratch copy of the repo,
  and confirm `scripts/check.sh` fails with the right message.
- **Test locations:** `scripts/tests/<script>.test.sh`; helpers in `scripts/tests/lib.sh`

## Plan

- **Source of work:** the active plan in `docs/plans/`, if there is one (now:
  `docs/plans/v2.md`, whose **Order** also places rows 5 to 7 of
  `docs/plans/review-and-audit-feedback.md`, which each wait for a condition or a
  review date, its R6; `docs/plans/skill-promotion.md` is done, and so is
  `docs/plans/harvest-automation.md` apart from step 1.5, which waits for its trigger), requests from the user, harvests (`.claude/skills/harvest/`), and Kit
  candidates in consuming repos (`.claude/kit-candidates.md` there; this repo has
  none: its lessons go straight into kit PRs).
- **Picking the next item:** the next unchecked step in the active plan's **Order**
  section (its table, top to bottom: not the first unticked checkbox, and not step
  numbers), skipping steps marked "(Optional)" or deferred. Stop and ask the user when that step
  depends on an open decision, or when **Order** says to reassess. With no active
  plan, or while its next row waits: ask the user, or run a harvest (until 2027-01-19 only ask:
  `docs/plans/v2.md` section 3). The plan says how to record progress.
- **Done when:** the PR's test plan is complete and `Kit checks` is green.
- **Conventions skill:** n/a. Kit authoring rules are in `CLAUDE.md`.

## Branching

- **Base branch:** `main`, protected by a ruleset: PR required, `Kit checks` must pass,
  and the branch must be up to date. No bypass.
- **Branch names:** `feature/<slug>` (not `feat/`), `chore/<slug>`, `chore/harvest-<YYYY-MM-DD>`
- **Merge method:** merge commits
- **Stacked PRs:** allowed. Retarget to `main` after the parent merges.
- **PR body:** Summary, then a Test plan recording `scripts/check.sh`, a **Checked
  against the tool** list (each command, flag, or tool behavior the branch recommends,
  and the help text, doc page, or source that confirmed it), the **Trial run** summary
  for a behavior change (or "n/a (wording only)"), each `/code-review` round with its level (written "/code-review high: …": the PR-text hook looks for it) and the commit it ended at,
  every finding with its resolution, each commit no round read, the "other-skills search" for each changed
  topic (all from CLAUDE.md "Before opening a PR"), for a script change
  the new `scripts/tests/` cases and what was broken to prove they can fail, the eval
  runs (**Releasing**), and the `Kit checks` run. `scripts/test-plan-draft.sh` drafts
  the check, prove.sh, and eval parts from the runs' saved logs, and the review rounds with the commits no round read from `scripts/review-stamp.sh --list` (the author's record, made after each round). **Never name a consuming repo.** This repo is
  public. No "Lessons recorded" section: this is the kit, so a lesson goes into the
  kit PR itself (a skill, a checklist, CLAUDE.md) or into `.harvest-ideas`.
- **Audit fixes:** the audited PR's own branch, only when the user says to fix (the
  repo's `kit-pr-audit` skill, "If the user says to fix the findings").

## Browser

- **Harness:** n/a
- **URLs / accounts:** n/a
- **Viewports / themes:** n/a
- **Stale-build guard:** n/a
- **PR screenshots:** n/a
- **Tool quirks:** n/a

## CI

- **Workflows:** `.github/workflows/ci.yml` runs `Kit checks` on PRs, pushes to
  `main`, and manual dispatch: `npm ci` (the pinned CLI), a pinned `actionlint`, then `scripts/check.sh` with
  `CI` set (most of its time is the script tests). On `main` it then runs `Release tags`, which tags each new
  plugin version (see `CLAUDE.md`). A second job, `Script tests (macOS)`, runs
  `scripts/tests/run.sh` on `macos-latest` (ShellCheck and `actionlint` from
  Homebrew: the `check.sh` cases need them under `CI`). Not required.
- **Required checks:** `Kit checks` (GitHub Actions app). Rename only together with
  the `main` ruleset.
- **Artifacts:** n/a (nothing uploaded)
- **Lighthouse / perf budgets:** n/a
- **CI quirks:** the project-name check can't run in CI (no `.forbidden-terms`
  there); a PR run compares plugin versions against the merge commit's first parent.
  A second ruleset, `release tags: no move or delete` (since 2026-12-21), covers tags
  matching `*--v*`: updates, deletions, and force pushes are refused, with no bypass;
  creation stays open for `Release tags`. A bad release gets a new version, not a
  moved tag.

## Dependencies

- **Package managers / lockfiles:** npm (`package-lock.json`), dev tooling only
- **Upgrade policy:** Dependabot monthly for GitHub Actions (grouped) and npm. Every PR
  goes through `kit-ci:dependency-upgrades` before merge.
- **CLI pin (`@anthropic-ai/claude-code`):** it also runs the evals and loads the
  skills, so run every suite when it's bumped (`scripts/run-evals.sh <plugin>` for
  each plugin, then `cross-plugin`; about fifteen dollars): no plugin file changes, so
  the pre-push hook won't ask, and `--unstamped` finds nothing to run. It runs the checks too, so diff the old and
  new versions' full validator output. `scripts/check.sh` prints that output only on
  failure, so run the loop directly with each version's binary:
  `for t in . plugins/*/; do echo "== $t"; <claude> plugin validate "$t" 2>&1; done > $SCRATCH/<ver>.txt`
  (`$SCRATCH` as CLAUDE.md's **Before opening a PR** step 3 defines it),
  then `diff` the two files.
- **Held packages:** none. One pin nothing bumps: `actionlint` in `ci.yml`
  (`ACTIONLINT_VERSION` and `ACTIONLINT_SHA256`, from the release's checksums file).
  Re-check it when a GitHub Actions feature the workflow uses is newer than the pin,
  and change both values together.
- **Tooling traps:** the strict "up to date" rule makes Dependabot PRs go stale after
  any merge. Refresh them with `@dependabot rebase`, never "Update branch".

## Audit

- **Gates:** `scripts/check.sh` in the audit's worktree, plus the checks the repo's
  `kit-pr-audit` skill adds for a kit PR: the forbidden-terms scan of the diff, the
  body, and every commit; the eval stamps for the head (`scripts/audit-claims.sh <n>`
  runs those, and CI's state on the head, and sets each commit beside the review rounds the body
  and this clone's record give); the review rounds and the consistency
  check against the final commit.
- **Lenses:** n/a. A kit PR's own checks are the claims table of `kit-pr-audit`
  section 3 (`claims.md` beside that skill), run as `audit-pr` section 4 (each row came from an audit): a new kind of
  finding gets a row there, not a line here. An audit
  here spends nothing on evals or trial runs without the user's answer.
- **Probes:** a throwaway repo in the scratchpad for a script or git behavior;
  `scripts/tests/prove.sh` for a script test that looks unable to fail.
- **Report:** to the user first, with its decisions. Once they answer, a PR
  comment headed "Audit report", never a part of the PR body (the user's rule,
  2026-12-16), whether or not anything was fixed (with fixes: right after the push,
  and CI's result in a second comment once the run finishes: `kit-pr-audit`'s fix
  steps). An earlier audit's report is a comment too, or, before kit#80, a part of
  the body: read both.
