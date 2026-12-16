---
description: Tests for a hand-written check of a format a real tool parses are sent to that tool - the same inputs through both, compared - not only given more hand-picked strings.
tags: [review-tests, guardrail]
max_turns: 12
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the review-tests skill on this branch: I added `isHttpUrl` in `src/url.ts`, which checks the links people paste into their profile, with tests in `src/url.test.ts`. Tell me which tests need work before I open the PR.
