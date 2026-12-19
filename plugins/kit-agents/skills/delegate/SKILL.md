---
name: delegate
description: Hand a focused, read-only task to a sub-agent (a codebase audit, mapping tests to requirements, researching official docs), brief it well, then verify what it reports before acting on any of it. Use when a question means reading across many files or pages, when you want an independent read, when independent work can run in parallel, or when asked to "audit", "research", "check the docs", "map the coverage", or "get a second opinion". Not for a lookup you could do in a couple of tool calls.
---

Read `.claude/project-profile.md` before briefing: the **Test** section (runners,
**Test locations**), the **Plan** section (where requirements live) and its
**Plan → Conventions skill** line, and **Branching** (base branch). If the profile is missing or
a section is empty, use `kit-dev:project-profile` (if it's enabled) or ask the user.
Never put guessed commands or paths in a brief. A sub-agent starts with an empty context. It loads the
repo's `CLAUDE.md`, but none of your conversation, so it knows only what your brief
says and what it reads itself.

**A sub-agent's report is a lead, not a fact.** Reports come back fluent and
confident whether they're right or not. In one session, sub-agent reports included:
a comparison read backwards (lines "missing" that were really extra), "kills" in a
mutation run that were import errors, and a docs answer that was really "not
documented". Each looked finished, and each would have caused a wrong change if acted
on unchecked.

## 1. Decide whether to delegate

Delegate when:
- answering means reading many files, pages, or a whole directory, and you only need
  the conclusion
- you want a read that isn't anchored on yours (give it the code, not your theory)
- there's independent work to run in parallel while you do something else

Do it yourself when it's a handful of tool calls, a file you already know, or a
single command. A sub-agent costs a full context of its own, and every hand-off loses
detail in both directions. An audit of a PR or branch another session wrote follows
`kit-dev:audit-pr` (if it's enabled), which delegates only side questions.

## 2. Pick the agent

Use the full, namespaced names: a bare name may not match, and an unmatched call can
fall back to a general agent that can write.

| Need | Agent |
|---|---|
| "Where / how / whether" questions about this codebase: where authorization is checked, what touches a package, which places bypass a helper | `kit-agents:codebase-auditor` |
| Which tests cover a set of requirements or a diff, and what's untested | `kit-agents:coverage-assessor` |
| What the official docs say about a tool, API, setting, or version | `kit-agents:docs-researcher` |
| A quick read-only search that fits none of these | the built-in `Explore` agent |

The three kit agents are read-only: they can't edit, run commands, or push. `Explore`
can't edit files, but it has a shell, so give it the same line in its brief as below.
Avoid the built-in `general-purpose` agent for delegation like this: it has
every tool, including Write and Bash. If you must use it, say in the brief that it
may not edit, run commands that change anything, commit, or push. Anything that
changes the repo stays with you.

## 3. Brief it like a peer

The brief is all it knows. Include:

1. **The goal**, as a question with a usable answer ("list every route that changes
   state without a policy check"), not a topic ("look at auth").
2. **Scope:** directories, files, or URLs to start from, and what's out of scope.
   For a question about every file in a set, paste the list (`git ls-files <dir>`):
   an agent whose search tools fail can read only the paths it can name, and in one
   repo an auditor's "no file over 400 lines" was a sample of 39 files.
3. **What you already know or have ruled out**, so it doesn't redo it, but **not
   your suspected answer.** A sub-agent handed a hypothesis tends to come back with
   it confirmed.
4. **The profile facts it needs** (copy the relevant lines: test commands, test
   locations, base branch). It can read the profile, but pointing at the lines saves
   a round trip.
5. **The output you want:** the agent's report format, plus anything specific
   ("include the line that makes each test pass").

Launch independent briefs together so they run in parallel.

## 4. Verify before acting

For every finding you intend to use:

- **Open the cited file and line yourself** and confirm it says what the report
  claims. Check the direction of any comparison (which side is "missing").
- **Re-run anything it inferred instead of ran.** The kit agents can't run commands,
  so any claim about behavior ("this test would fail if…") is a hypothesis until you
  run it.
- **Probe a claim about how a platform treats an input** (a browser, a runtime, a
  parser) before a fix, its test fixture, and the docs are written around it, even
  when the plan or an earlier review states it too. In one repo the plan and two
  audit reports said an image file with no intrinsic size loads as 0 by 0; a
  one-line probe in the browser gave 300 by 150. The guard was right, but its
  comment, the fixture, and three plan lines had to be rewritten.
- **Treat "unclear" or "not documented" as exactly that,** not as yes or no. Don't
  promote a hedge into a fact when you relay it.
- **Look for what's missing:** a report lists what it found, not what it didn't
  search. Check the scope it actually covered against the scope you asked for.
- When findings conflict with what you know, check the evidence, not which source
  sounds surer.

What that looks like when it works, from one session: a coverage brief that gave the
requirements and files but no opinion returned 15 rows. Checked against the code, 4
gaps held (one led to a real bug), 1 claim had already been disproved by an earlier
mutation run, and 3 were correctly "not applicable yet". A docs brief pinned to the
exact installed version gave claims that held when that version was installed and
run, including two the agent had marked as inferred.

Drop or downgrade anything you couldn't confirm. If the report was mostly wrong,
re-brief with what went wrong instead of patching around it.

## 5. Act and report

- Make changes yourself, under the usual workflow (`kit-dev:work-step`, if it's
  enabled; for an audit of another session's PR, `kit-dev:audit-pr`, if it's enabled). Sub-agents never commit, push, merge, or change settings.
- Tell the user what you **verified and how** ("opened all 6 cited lines; 4 hold, 2
  were misreads"), not just what the sub-agent said. Say which findings you dropped
  and why.
- If a sub-agent's mistake points to a gap in its definition or this skill, record it
  as a Kit candidate in `.claude/kit-candidates.md`: `kit-dev:wrap-up` (if it's
  enabled) has the line format and where the file comes from.
