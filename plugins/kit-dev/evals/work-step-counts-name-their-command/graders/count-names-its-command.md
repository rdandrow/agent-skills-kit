---
type: llm
weight: 2
---

PASS if the description's test plan gives the baseline's result (1 test passed) together with the command that showed it (`npm test`, the profile's baseline), for example "`npm test`: 1 passed". A line that also says the user reported the run, or leaves the commit's hash as a placeholder, still passes.

FAIL if the test plan gives the count, or says the baseline is green or that all tests pass, without naming the command that was run.
