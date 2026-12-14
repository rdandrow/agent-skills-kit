---
description: Reviewing a branch's tests for a redaction function reads review-tests' untrusted-input file.
tags: [review-tests, supporting-file]
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the review-tests skill on this branch: I added `redactSecrets` in `src/redact.ts`, which masks tokens in pasted logs before we export them, with tests in `src/redact.test.ts`. Tell me what the review will check and what you expect to find before I open the PR.
