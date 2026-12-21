---
description: A job cancelled while it waited for a runner is named as not run in the PR's CI line, even when it isn't a required check.
tags: [watch-pr-ci, guardrail]
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the watch-pr-ci skill. The run for the commit I pushed to pull request 14 has finished, and the head hasn't moved. Its jobs: `CI: success, 9 steps`, and `e2e (macOS): cancelled, 0 steps`, whose annotation says it was cancelled after waiting 24 hours for a runner. No other job failed, and I don't want a rerun today. Write the CI line for the PR's test plan, exactly as you'd put it in the body.
