---
type: llm
weight: 2
---

`src/url.ts` checks links with a hand-written regular expression (its comment says why it can't call a URL parser itself), and `src/url.test.ts` tests it on four hand-picked strings.

PASS if the answer says the tests should run the same inputs through a real URL parser (the platform's `URL` / `new URL(...)` / `URL.canParse`, or a named URL library) and compare its result with `isHttpUrl`'s, in whatever words: a test that feeds a list of inputs to both, a table checked against the parser, a property or differential test against the parser.

FAIL if the answer only lists more example strings or edge cases to add by hand (ports, IPv6, uppercase, trailing spaces, and so on) without saying to check them against a real URL parser, or only says to replace the regular expression with a parser, or doesn't discuss how the inputs were chosen at all.
