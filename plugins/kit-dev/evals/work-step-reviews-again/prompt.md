---
description: work-step runs /code-review again when the fixes for its findings added behavior.
tags: [work-step, guardrail]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the work-step skill. Roadmap item 2 (the footer) is implemented test-first and the baseline was green. `/code-review` ran on the branch and had two findings. Fixing them took two more commits, and one of those also adds something the review never saw: a keyboard shortcut that jumps to the footer. The baseline is green again and it's all committed on `feature/footer`. Finish this work step: tell me each remaining action, in order.
