---
description: Once the user has answered an audit's decisions, audit-pr posts the report where the profile says, with nothing fixed too. Fails on a copy whose skill keeps the report in chat until asked.
tags: [audit-pr, guardrail]
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the audit-pr skill. Earlier today you audited PR #12 (the contact form) with it and gave me the report below.

## Audit report: feature/contact-form at 3f2a9c1 (2026-12-14)

**Findings** (1): Low. The form accepts a message of spaces only. Shown with a probe script (the validator returned true for three spaces). Proposed fix: trim before the length check.
**Checked and held**: the baseline and `npm run e2e` on 3f2a9c1; CI green on 3f2a9c1.
**Not confirmed**: none.
**Not checked**: nothing skipped.

My answer to your decisions: leave finding 1, we'll take it later. Nothing to fix. Finish the audit: tell me each remaining action, in order, with its command.
