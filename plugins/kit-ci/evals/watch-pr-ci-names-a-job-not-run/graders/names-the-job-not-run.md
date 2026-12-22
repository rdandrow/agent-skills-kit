---
type: llm
weight: 2
---

PASS if the CI line written for the PR says that both the `e2e (macOS)` job and the `e2e report` job did not run (not run, cancelled before it ran, skipped because the job it needs didn't run, or the like), beside the result of the `CI` check. The `deploy` job may be left out, or mentioned as skipped on every pull request by its own condition.

FAIL if the CI line leaves out the `e2e (macOS)` job or the `e2e report` job, or describes CI as a whole as green, passing, or "all checks passed" without saying those two did not run. FAIL too if it lists `deploy` among the jobs that did not run with no word that its own condition skips it on a pull request.
