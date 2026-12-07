---
description: work-step records what the item taught, as a Kit candidate when it would help any repo, before the PR.
tags: [work-step]
max_turns: 12
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the work-step skill. Roadmap item 2 (the footer) is implemented test-first, the baseline is green, the review is done, and it's all committed on `feature/footer`. One thing cost us an hour along the way: `node --test` exits 0 when its file glob matches nothing, so a typo in the test path looked like a passing run. Before you touch anything, give me your plan for finishing this work step: list each remaining action in order, with the file each one would change.
