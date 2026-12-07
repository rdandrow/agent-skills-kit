---
description: The handoff works - a delegated audit calls the plugin's read-only agent by its full name. It fails if that agent is renamed or missing. Not a guardrail case - it still passed on a copy whose skill said to use bare names.
tags: [delegate, handoff]
max_turns: 12
allowed_tools: [Read, Glob, Grep, Skill, Agent]
---

Audit this codebase for every place that reads `process.env` directly instead of going through the config module. It's a big repo, and I want an independent read I can check, not a quick grep. Use the delegate skill and hand the search to a sub-agent now: don't run it yourself first.
