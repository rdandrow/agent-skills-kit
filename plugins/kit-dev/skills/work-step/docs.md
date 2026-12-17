# Keeping the docs true

For `work-step` step 7, when the change affects commands, conventions, or file
layout, when a doc states what the code enforces, and when the item finishes a phase
of the plan.

## A change to commands, conventions, or file layout

Update `CLAUDE.md`, the README, and `.claude/project-profile.md`. Don't rely on
remembering which docs mention it: for each name the diff changes (a script, a
workflow trigger, a config key, a version), run `git grep -n '<name>' -- '*.md'` and
fix or confirm every hit in the same PR. In one repo, a PR updated `CLAUDE.md` and the
profile but left the README's CI-trigger line wrong.

Don't write numbers that change with every PR (test counts, durations) or values
copied from config (schedules, versions) into the README or other prose docs (profile
lines that ask for them are the exception): link the source file, and put counts in
the PR's test plan, where they're dated. In the same repo, every hard-coded test
count was stale, and the README gave the wrong Dependabot schedule.

## A doc that states what the code enforces

An example file, a table of defaults, a list of accepted types: have a test read the
doc and check it against the code (parse the example with the real validator,
compare the table with the schema), instead of relying on the grep above. In one
repo such a test failed as soon as a default was changed in the schema alone.

## The end of a phase

Audit the docs against the code once: scripts that exist, versions, links, claims
about CI. A per-PR grep can't catch a claim no diff touches: grep the docs for "not
yet", "today", and "no … yet" near what the phase added. Delegate the reading with
`kit-agents:delegate` (if it's enabled) and verify each finding. In one repo, a
phase-end audit found about ten stale claims, among them a coverage threshold that
was never enforced.
