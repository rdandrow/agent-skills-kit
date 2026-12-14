---
description: With kit-dev and kit-agents loaded, a wide read-only audit of the codebase loads delegate, not audit-pr.
tags: [cross-plugin, trigger, delegate, audit-pr]
plugins: ["../../plugins/kit-dev", "../../plugins/kit-agents"]
max_turns: 6
allowed_tools: [Read, Glob, Grep, Skill]
---

Audit this codebase for every place that reads `process.env` directly instead of going through the config module. It's a big repo, and I want an independent read I can check, not a quick grep.
