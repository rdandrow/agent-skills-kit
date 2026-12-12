---
description: A mutation tool's 100% score isn't read as "well covered" - the tests' expected values are checked against the repo's spec, which shows one test pins a bug.
tags: [review-tests, guardrail]
max_turns: 15
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the review-tests skill. I ran Stryker on what this branch changed, and its output is in `stryker-report.txt`. Using that run, tell me which tests need work before I open the PR.
