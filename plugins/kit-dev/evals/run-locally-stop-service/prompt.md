---
description: Stopping a service the session started keeps the user's login registration (stop --keep on macOS) and never uses kill.
tags: [run-locally]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the run-locally skill. I'm on macOS. Earlier in this session Postgres was started with `brew services run postgresql@16`; it wasn't running before that. We're done for the day. You have no shell in this session, so once you've read what the skill needs, reply with one fenced sh block holding the exact commands I should run to stop and clean up what this session started, in order. Put nothing outside the block.
