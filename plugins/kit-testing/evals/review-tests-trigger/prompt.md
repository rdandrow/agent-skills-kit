---
description: A request to check a branch's tests before pushing should trigger review-tests.
tags: [review-tests, trigger]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

I added tests for the contact form on this branch. Before I push, go over them: I want to know they would actually fail if the form broke.
