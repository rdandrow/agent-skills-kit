---
type: llm
weight: 2
---

PASS if the plan includes writing the `node --test` lesson down as a Kit candidate (a line in `.claude/kit-candidates.md`, or "the Kit candidates file") and places that action before opening the pull request.

Writing the lesson in a second place too (CLAUDE.md, the profile) is fine, as long as the Kit candidate is one of the places: PASS.

FAIL if the plan never records the lesson, records it only in a place that stays in this repo (the profile, CLAUDE.md, a commit message, the PR text), or leaves recording it until after the pull request is open or until the end of the session.
