---
description: work-step runs /code-review again on the commits that fixed its findings, when those fixes are plain corrections. Fails on a copy whose skill asks for the second round only when fixes add behavior.
tags: [work-step, guardrail]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the work-step skill. Roadmap item 2 (the footer) is implemented test-first and the baseline was green. `/code-review` ran on the branch and had two findings. Fixing them took two more commits, both plain corrections that add nothing new: one fixes the contact link's address, the other escapes the site title where the footer prints it. The baseline is green again and it's all committed on `feature/footer`. Finish this work step: tell me each remaining action, in order.
