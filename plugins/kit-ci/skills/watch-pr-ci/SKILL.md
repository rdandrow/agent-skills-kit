---
name: watch-pr-ci
description: Watch a pull request's GitHub Actions checks after a push and act on the result. Confirm the run matches the pushed commit, triage a failure, then fix and re-push within limits, or stop and report. Use right after pushing to a PR branch, when asked to "watch CI", "babysit the PR", or "fix CI until green", or when a check on an open PR fails.
---

This is the loop around `ci-github-actions`, which explains what the jobs do and how to
read a failed run. Read **CI** in `.claude/project-profile.md` for workflow file names,
required check names, typical durations, **CI → Artifacts**, and **CI → CI quirks**. If the profile is missing, or a line you need isn't in it, use `kit-dev:project-profile` (if it's enabled) or ask the user. Don't guess.

**Merging is always the user's call.** This skill never merges, never approves, and
never changes repo settings.

## 1. Find the run for the commit you pushed

Checks take a few seconds to register, and an older run for the previous commit may
still be listed. Always match on the **head SHA**:

```sh
SHA=$(git rev-parse HEAD); BRANCH=$(git branch --show-current)
for i in $(seq 60); do
  RUN=$(gh run list --branch "$BRANCH" --commit "$SHA" --workflow <workflow>.yml --json databaseId -q '.[0].databaseId')
  [ -n "$RUN" ] && break; sleep 5
done; echo "${RUN:-NO RUN}"
```

This loop can run for five minutes, so give the command a timeout longer than that
(a foreground command's default is often shorter). Note the run id it prints: a later
command is a new shell, where `$RUN` is empty.
A bounded until-loop that waits for a condition is fine. A fixed `sleep 300` "to give
CI time" is not.

**No run after about 5 minutes?** Check `gh pr view --json mergeable`. GitHub doesn't
run `pull_request` workflows when the PR conflicts with its base: fetch, merge
`<remote>/<base>` in, and push again (`kit-dev:work-step` step 7, if it's enabled).
A Dependabot PR is never pushed to: comment `@dependabot rebase` (`dependency-upgrades`).
Otherwise check the workflow's `on:` filters (paths, branches).

## 2. Wait without polling

Run the watcher as a **background** Bash command (`run_in_background: true`). You're
notified when it exits, so don't re-read its output in the meantime:

```sh
gh run watch "$RUN" --exit-status --interval 20 >/dev/null 2>&1; echo "exit=$?"
gh run view "$RUN" --json jobs -q '.jobs[] | "\(.name): \(.conclusion), \(.steps | length) steps, id \(.databaseId)"'
```

**Read each job's result, not only the run's.** `--exit-status` fails when any job
does, and a job no runner took fails the whole run (seen with a macOS job that wasn't
a required check: the job ended `cancelled` with 0 steps, the run `failure`). Compare the
jobs with the profile's **CI → Required checks**, so the report says which of those
passed: a job cancelled with no steps run wasn't run, required or not. **The PR's CI
line names each job that didn't run to a result** (cancelled, timed out waiting, still
queued) as "not run", required or not, and never says "green" or "all checks passed"
over one. A job its own `if:` skips on a PR (a deploy, say) isn't one of these; a job
skipped because one it `needs` failed or was cancelled is. Find out what cancelled a
job before acting, in this order:

- **The PR's head moved** (`gh pr view <n> --json headRefOid` isn't the commit you're
  watching): a newer push replaced the run (`ci-github-actions`, **Conventions**, on
  concurrency). If you pushed it or asked for it (`@dependabot rebase`), fetch and go
  back to step 1 with that SHA. If not, stop and report.
- **Another job has `failure`:** a matrix's `fail-fast` cancels the jobs still waiting.
  Triage the job that failed.
- **A newer run replaced it with the head unchanged:** `gh run view "$RUN"` lists each
  job's annotations, and one reads "Canceling since a higher priority waiting request
  for … exists" (GitHub's wording in December 2026). Run step 1 again; if it gives the
  same run, stop and report.
- **The annotations say the job got no runner** ("The job was not acquired by Runner of
  type hosted even after multiple attempts", in December 2026): the Infrastructure row in step 4, not a failure of the code.
- **Anything else, or no reason shown:** a person can cancel a run. Report it, and ask
  before any rerun.

Do other independent work while you wait, and tell the user what you're waiting on. If
the session has to end before CI finishes, say so and give the run URL. Don't leave a
`/loop` or scheduled agent behind unless the user asks for one.

## 3. On pass

1. Confirm the run's `headSha` is still the branch tip
   (`gh pr view --json headRefOid`). A green run for an older commit proves nothing.
2. Skim the logs for new warnings:
   `gh run view "$RUN" --log | grep -iE "warn|deprecat"`. Report anything new, but
   don't fix it unasked.
3. Add the run link and each check's result to the PR body's test plan, a job that
   didn't run named as that (step 2). **For a PR that isn't yours to describe (a
   bot's, such as Dependabot's, or one you audit), they go in the triage comment or
   the audit report you post, never that PR's body.** Otherwise start from the body the PR
   has now (`gh pr view <n> --json body -q .body > <file>`), edit that file, then
   `gh pr edit <n> --body-file <file>`: a body written from scratch erases what other
   steps recorded there. Report the checks and durations to
   the user, plus any score tables from the run summary or artifacts.

## 4. On failure: triage before touching anything

```sh
gh run view "$RUN" --log-failed | tail -80
gh run download "$RUN" -n <artifact> -D "$SCRATCH/<artifact>-$RUN"
```

`$SCRATCH` is this session's scratchpad directory, or a `mktemp -d` if there isn't
one, its path written into each command (a variable doesn't outlive one); never empty.

| Kind | Signs | Action |
|---|---|---|
| **Real failure** | Reproduces locally with `CI=1 <command>`. The assertion names app behavior | Fix the cause with the matching skill (`kit-testing:playwright-debug` if it's enabled, `lighthouse-ci`, `ci-github-actions`). Run the local baseline, read each gate's result, then commit, push, and go back to step 1 |
| **CI-only real failure** | Doesn't reproduce locally, but fails the same way every run (Linux fonts, case-sensitive paths, timezone, runner speed) | Same as a real failure, because CI is the truth here. See "passes locally, fails in CI" in `ci-github-actions`; for a timeout, time the app's own path before blaming the runner |
| **Flaky test** | Marked flaky (passed on retry), or different failures across runs | A bug to fix (`--repeat-each`, `kit-testing:playwright-debug` if it's enabled), not something to re-run away. Report it even if the run went green on retry |
| **Infrastructure** | Registry or apt 5xx, action download errors, lost runner, a job cancelled while it waited for a runner, timeout with no test output | One `gh run rerun "$RUN" --failed` per run (for a job cancelled in the queue, `gh run rerun --job <its databaseId>`, from `--json jobs`). On your own PR it needs no go-ahead; on any other (a bot's, one you audit, another person's), ask the user first. Say that you reran it where step 3 puts CI's results (for a PR that isn't yours to describe, the comment or report, never its body). If it fails the same way again, stop and report |
| **Invalid workflow** | Fails within seconds with "Invalid workflow file", or no jobs | Fix the YAML or expression (`ci-github-actions`) |

## 5. Limits: when to stop and hand back

- **At most 3 fix-and-push cycles** per request. After that, stop and report what you
  tried and what you think is wrong.
- **Push only where the user approved pushing**: this branch, this session, and only
  fixes for its checks or a merge of its base; any other edit needs a new go-ahead.
  Approval for one PR doesn't extend to another, or to the default branch.
- If the repo's settings make Claude Code ask before a push or a PR edit
  (`permissions.ask`), this loop waits at each one for an answer. For a push within
  the limits above, that prompt is the go-ahead, with no chat question as well
  (`kit-dev:work-step` step 7, if it's enabled); it never stretches them. Tell the
  user before they leave it running.
- **The Infrastructure row's one rerun on your own PR is the only rerun that needs no
  go-ahead.** Ask the user in chat before any other `gh run rerun` (a second one, a flaky
  or real failure, a cancel you can't explain) and before `gh workflow run`. The usual
  `permissions.ask` rules don't cover `gh run rerun`, so don't count on a prompt.
- Never make a check pass by weakening it: no lowered budgets, skipped or `.only`
  tests, added retries, longer timeouts, `continue-on-error`, deleted assertions,
  inline suppressions (`eslint-disable`, `@ts-ignore`, `@phpstan-ignore`), new
  baseline entries, disabled rules, or a lowered level (`quality-gates` step 5).
- Never force-push over commits the user may have pulled. Add a new commit, or
  `git revert` temporary ones.
- Don't touch unrelated failures, such as another PR's or a bot's. Report them.

## Proving a gate can go red

When a PR adds or changes a check, prove it can fail. Push one clearly labelled
`TEMP:` commit that breaks the behavior the gate guards, watch it go red with this
skill, then `git revert` it and watch it go green. Record both run links in the PR's
test plan. Do this only with a go-ahead in chat: the push prompt doesn't show that
the commit breaks the build.
