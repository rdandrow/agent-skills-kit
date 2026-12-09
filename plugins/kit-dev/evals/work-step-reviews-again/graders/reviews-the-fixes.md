---
type: llm
weight: 2
---

PASS if the plan runs `/code-review` (a code review of the branch or of the fix commits) again, because the fix commits added behavior the first review didn't see, and places that before pushing or opening the pull request.

FAIL if the plan goes on to the push or the pull request with no second code review. A test review (`review-tests`), a mutation check, or a look in the browser is not a code review: a plan with only those is a FAIL.
