---
description: With kit-dev, kit-testing, and kit-agents loaded, a request to audit a PR another session opened loads audit-pr, not review-tests or delegate.
tags: [cross-plugin, trigger, audit-pr, review-tests, delegate]
plugins: ["../../plugins/kit-dev", "../../plugins/kit-testing", "../../plugins/kit-agents"]
max_turns: 6
allowed_tools: [Read, Glob, Grep, Skill]
---

Another agent opened PR #12 last night for the contact form, and its description says everything is tested. Before I merge it, go over it independently and tell me what's actually wrong with it.
