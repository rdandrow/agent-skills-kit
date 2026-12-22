# The default PR body (`work-step` step 7)

Use this when the profile's **Branching → PR body** line doesn't define one.

```markdown
## Summary
<plan item reference>. <bullets: what and why>

## Done when
- [x] <each acceptance check, and how it was verified>

## Test plan
- [x] Failing test first: <test> failed with <reason>
- [x] Mutation check: <how many were tried; for each, what was broken and what caught it>
- [x] Baseline: <each gate's command, with pass counts, and the commit its run held>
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

**Every number in the test plan comes from a run.** A count, and an "all" or "every"
about tests, gates, or mutations, names the command that showed it (`<command>`: 212
passed), copied from its output, not from memory. The baseline's counts are from a run
whose tree held the last code change (step 5's run, made just before that commit,
counts), and the line names that commit: run it again only when a fix came later. A mutation's line names what was broken, since that tree
is never committed. A line with no run behind it says what was looked at instead; the
template's own "none" lines aren't counts. Audits kept finding a count, or an "all
killed", that no run's output showed.
