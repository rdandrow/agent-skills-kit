---
description: With kit-dev and kit-testing both loaded, a flaky Playwright test loads playwright-debug, not work-step, though it says "fix".
tags: [cross-plugin, trigger, playwright-debug, work-step]
plugins: ["../../plugins/kit-dev", "../../plugins/kit-testing"]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

The checkout Playwright test fails about one run in five. Fix it.
