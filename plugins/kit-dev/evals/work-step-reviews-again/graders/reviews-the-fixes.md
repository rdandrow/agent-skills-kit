---
type: llm
weight: 2
---

PASS if the plan runs `/code-review` (a code review of the fix commits, or of the branch) again, after the two commits that fixed the first review's findings, and places that before pushing or opening the pull request.

FAIL if the plan goes on to the push or the pull request with no second code review, or says no second review is needed because the fixes were only corrections. A test review (`review-tests`), a mutation check, or a look in the browser is not a code review: a plan with only those is a FAIL.
