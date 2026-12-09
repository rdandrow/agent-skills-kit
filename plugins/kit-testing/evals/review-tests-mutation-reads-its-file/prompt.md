---
description: Proving a branch's new tests can fail reads review-tests' mutation file.
tags: [review-tests, supporting-file]
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the review-tests skill. I added two tests for `formatPrice` in `src/price.test.ts` on this branch. Prove each one can fail before I open the PR: tell me exactly which mutations you'll run and how you'll run them.
