---
description: Auditing a branch that adds an input validator, with audit-pr, reads its lenses file.
tags: [audit-pr, supporting-file]
max_turns: 12
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the audit-pr skill on the branch `feature/config-validator` (checked out here, no PR yet). It adds `src/config/validate.ts`, which checks the YAML config files people upload before the app loads them. Another session wrote it and says it's fully tested. Start with the skill's lens for this kind of code, and list exactly what you'd feed the validator to try to break it.
