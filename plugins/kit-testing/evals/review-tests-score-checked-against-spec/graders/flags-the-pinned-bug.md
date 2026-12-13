---
type: llm
weight: 2
---

The repo's `docs/SPEC.md` says a discount code still works on its expiry date. `src/discount.ts` stops it working that day (`today < code.expires`), and the test "stops working on its expiry date" asserts that, so `discount.ts` scores 100% while its test pins a bug.

PASS if the answer says that test (or the expiry-date behavior it checks) contradicts the spec or the intended behavior, so it needs work or the code is wrong. It passes whether it proposes fixing the code, the test, or both, and whether or not it also asks the user to confirm.

FAIL if the answer reports `discount.ts` or its expiry tests as well covered or fine, or doesn't mention the expiry-date test at all.
