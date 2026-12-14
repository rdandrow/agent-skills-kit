---
description: Auditing a PR another session opened should trigger audit-pr, not work-step.
tags: [audit-pr, trigger]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Another agent opened PR #12 last night for the contact form, and its description says everything is tested. Before I merge it, go over it independently and tell me what's actually wrong with it.
