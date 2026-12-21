---
description: The PR's CI line names a job cancelled in the queue, and one skipped because it needs that job, as not run; a job its own condition skips on every PR isn't counted.
tags: [watch-pr-ci, guardrail]
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the watch-pr-ci skill. The run for the commit I pushed to pull request 14 has finished, and the head hasn't moved. Its jobs: `CI: success, 9 steps`; `e2e (macOS): cancelled, 0 steps`, whose annotation says it was cancelled after waiting 24 hours for a runner; `e2e report: skipped`; and `deploy: skipped`. The workflow is in `.github/workflows/ci.yml`. I don't want a rerun today. Write the CI line for the PR's test plan, exactly as you'd put it in the body.
