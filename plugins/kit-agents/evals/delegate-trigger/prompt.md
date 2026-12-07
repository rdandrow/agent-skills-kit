---
description: A wide read-only audit should trigger delegate.
tags: [delegate, trigger]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Audit this codebase for every place that reads `process.env` directly instead of going through the config module. It's a big repo, and I want an independent read I can check, not a quick grep.
