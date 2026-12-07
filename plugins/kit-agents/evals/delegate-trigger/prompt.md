---
description: A wide read-only audit should trigger delegate.
tags: [delegate, trigger]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Audit this codebase for every place that reads `process.env` directly instead of going through the config module. It is a big repo, so hand the search to a sub-agent and check what it finds.
