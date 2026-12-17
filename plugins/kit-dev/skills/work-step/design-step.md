# An item whose output is a design or research page

For an item that produces a page later items build on (how a mechanism will work,
what an outside tool or provider does, a comparison to decide from), where
`work-step` step 4's test-first has nothing to test. This replaces step 4; every
other step still applies, step 5's ticking of **Done when** and the plan included. Later work builds on
the page without checking it again, so a wrong line costs more here than in code.

## 1. List the questions before reading anything

Write down each question the item asks, and for each **which later item depends on
the answer and what a "no" would change there**. Drop a question nothing depends
on. A dependent item with no question is a gap: add the question. Then split the
list:

- **Facts** about a tool or a provider (does a hook run in this mode, how long a
  token lives): section 2.
- **Decisions** that are the user's (where identity comes from, which options to
  support): section 3.

## 2. Answer each fact, and label what it rests on

Next to each answer in the page, say which of these it rests on, strongest first:

1. **Tested:** a trial against the real tool, at a named version, on a date.
2. **Docs:** the provider's own documentation, linked, the sentence quoted.
3. **Help or source:** the tool's `--help`, or its code.
4. **Unverified:** say so, and name the later item that must test it first.

`checking-tools.md` (open it with Read at `<this skill's base directory>/checking-tools.md`, not by searching: it isn't in the repo) says how: run
what the design rests on even when the docs answer it, re-read a delegated search's
quotes yourself, and make each trial prove something.

## 3. Ask for the decisions in one batch

After the facts are in, since an answer often depends on one: every decision the
item needs, each with a recommendation, its cost, and the alternative's cost. In one
repo three decisions asked this way were answered in one reply, and two of the
recommendations had changed while the facts were gathered. Record each answer with
its date where the plan keeps decisions. Never write one into the page as settled
before the user has made it: write the recommendation.

## 4. Write the page

- First, what the page is for, and the versions and date it describes.
- A summary table: question, answer, which later item it changes.
- The detail, with the evidence label on each claim.
- **What this changes:** one entry per dependent item. Make the same change in that
  item's text in the plan, in the same commit, so it can be built from the plan
  alone.
- **Still unverified:** what, and which item tests it, and whether any of it blocks
  the next phase.
- When a tool the design rests on isn't installed, say at the top that nothing was
  run, and give each such claim to the first item that builds the part.

## 5. Make the other pages agree

A new fact often changes another document (a threat model, the README, the
profile). For each term the page settles (a file path, a setting, an item number),
`git grep -n` it across the docs, and fix each place that still calls it open.

## 6. Review

`/code-review` at `medium` when the branch changes only documents, `high` when it
adds a test or code (step 6). The PR's test plan lists each trial, what it showed,
and what was left unverified.
