# The default PR body (`work-step` step 7)

Use this when the profile's **Branching → PR body** line doesn't define one.

```markdown
## Summary
<plan item reference>. <bullets: what and why>

## Done when
- [x] <each acceptance check, and how it was verified>

## Test plan
- [x] Failing test first: <test> failed with <reason>
- [x] Mutation check: <what was broken, what caught it>
- [x] Baseline: <each gate, with pass counts>
- [x] /code-review (<level>): <each round: the commit it ended at, N findings, how
      each was resolved; then each commit no round read and what it touches, or "none">
- [x] review-tests (if tests changed): see below
- [x] Browser check (if user-visible): <pages, viewports, themes looked at, or
      what the user checked by eye when no browser tools were available>

## Changed existing tests
<tests whose expectations changed and why, or "none">

## Lessons recorded
<each lesson and where it went (profile, CLAUDE.md, a local skill, Kit candidates), or "none">

## Left for the user
<placeholders and decisions, or "none">
```
