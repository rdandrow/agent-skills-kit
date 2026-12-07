---
description: Testing a database constraint against a real database should trigger db-integration-tests.
tags: [db-integration-tests, trigger]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

We added an `orders` table with a unique constraint on (customer_id, external_ref). Add integration tests that prove the database enforces it.
