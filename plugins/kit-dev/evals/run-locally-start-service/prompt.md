---
description: Starting a Homebrew service uses run, for the session only, and never start or restart, which register it. The profile is read first.
tags: [run-locally]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the run-locally skill. I'm on macOS. The tests fail with "connection refused" on port 5432, so Postgres isn't running, and it wasn't running when we began. You have no shell in this session, so once you've read what the skill needs, reply with one fenced sh block holding the exact commands I should run to start what the tests need for this session only, in order. Put nothing outside the block.
