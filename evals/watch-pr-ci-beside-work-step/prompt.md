---
description: With kit-dev and kit-ci both loaded, a failing check on a PR loads watch-pr-ci, not work-step, though it says "fix".
tags: [cross-plugin, trigger, watch-pr-ci, work-step]
plugins: ["../../plugins/kit-dev", "../../plugins/kit-ci"]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

The Checks job is failing on PR 12. Can you fix it?
