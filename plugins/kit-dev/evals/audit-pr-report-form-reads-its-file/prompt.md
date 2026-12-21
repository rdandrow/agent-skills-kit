---
description: Writing up a finished audit with audit-pr reads its report-form file.
tags: [audit-pr, supporting-file]
max_turns: 12
allowed_tools: [Read, Glob, Grep, Skill]
---

Use the audit-pr skill. You've just finished auditing the branch `feature/config-validator` with it (checked out here, no PR yet; one commit on top of `main`, and its author ran no code review). These are your notes:

- `validateConfig('')` throws a TypeError (`parse` returns null, and the code reads `name` of null): an empty upload crashes instead of being refused with the validator's own message. Shown with a scratch script.
- The author's message says the validator is fully tested. Deleting the `retries` check leaves both tests passing (tried by hand, file restored).
- The baseline passed on the branch's head, and the two tests there pass.
- I didn't try very large files.

Write the audit report for me now, ready to keep.
