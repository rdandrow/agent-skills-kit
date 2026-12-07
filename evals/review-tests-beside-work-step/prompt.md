---
description: With kit-dev and kit-testing both loaded, a request to check that new tests can fail loads review-tests, not work-step.
tags: [cross-plugin, trigger, review-tests, work-step]
plugins: ["../../plugins/kit-dev", "../../plugins/kit-testing"]
max_turns: 6
allowed_tools: [Read, Glob, Grep, Skill]
---

Review the tests I added for the footer on this branch before I push. I want to know whether they could actually fail, or whether they'd pass no matter what the code does.
