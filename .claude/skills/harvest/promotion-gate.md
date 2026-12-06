# Deciding a candidate

Read this from the `harvest` skill. **The four decisions below and section 4 (Record
it) apply to every open candidate**, whatever it targets: a lesson for an existing
skill can be deferred too (say, until a tool's next release). Sections 1 to 3 are
for a candidate no kit skill holds yet: a Kit candidates line with a `new` target, a
local skill, or an idea due in `.harvest-ideas`. The scope they test against is
CLAUDE.md's **What belongs in the kit**.

**Every candidate leaves the harvest with one of four decisions.** Nothing waits
without a named condition and a date.

| Decision | When | Reported to the repo as |
|---|---|---|
| **Taken** | It fits an existing skill as a section, or it passed the gate below and its skill is written | `covered kit#<PR>` |
| **Declined** | It fails a gate step, or it's out of scope. Say which, in one line | `declined` |
| **Proposed** | A new-skill candidate passed G1 to G4, and the user hasn't decided yet or the rest of the gate can't run yet (below) | `deferred` (waiting on that) |
| **Deferred** | Something specific has to happen first: a prototype, usage data, a tool release | `deferred` (waiting on that) |

"Proposed" exists only inside a harvest. In the repo's file the line is `deferred`
either way, and its block in `.harvest-ideas` says what it waits on.

## 1. Sort it

| The candidate is… | Path |
|---|---|
| **A workflow** an agent runs: steps, checks, a stopping point | The gate (section 2) |
| **Guidance**: a rule, a trap, a design check | A section of an existing skill if one fits (then it's **taken**, like any lesson). Otherwise the gate, as a guidance skill |
| **Specific to one application framework or library**, not a tool repos on different stacks share (a test runner, a CI service, a browser driver) | **Declined**: it stays a local skill or a profile quirk |

## 2. The gate

In order. Failing a step means "stays local": **declined**, with that step as the
reason. G1 to G4 are evidence you gather and put to the user as a proposal (section
3). G5 to G7 happen on the branch, after the user says yes.

- **G1 Origin.** It comes from work that happened: an incident, a local skill in
  use, or the user's own request during real work. Not speculation. Quote the
  candidate line, the local skill's path, or what the user asked and when.
- **G2 Scope.** It meets both conditions in CLAUDE.md's **What belongs in the kit**.
- **G3 Generality.** Draft the profile lines it would read. Every fact about the
  origin repo must become a profile line of a *kind* other repos have (a command, a
  port, a path, a tool's name). A step that only works with one application
  framework fails here.
- **G4 Overlap and cost.**
  - Compare it with every kit skill's description
    (`git grep -n '^description:' -- 'plugins/*/skills/*/SKILL.md'`).
    If one fits closely, it's a section of that skill, not a new one: a section adds
    nothing to the skill listing, which is already at its budget where it was measured.
  - List each source repo's local skill with the same name or purpose. The origin's
    own is the one G7 replaces. One in another repo is more evidence to merge in.
  - Record the draft description's length in characters, and ask the user for the
    listing size **before**: they run `/context` in the reference repo (the one
    from step 0.2 of `docs/plans/skill-promotion.md`; ask them which, its name isn't
    in this repo) and pass on the Skills row (it's an interactive command, so only they can). Before and after
    are measured in that same repo on the same model.
- **G5 Second-stack trial.** A headless trial run (CLAUDE.md, **Before opening a
  PR**, step 3) on a stack that differs from the origin's, with the profile lines
  from G3 already in the trial's profile (a headless run can't edit files under
  `.claude/`). Prefer a throwaway repo in the scratchpad. Use a throwaway worktree
  of a second-stack source repo only when the behavior needs that repo's setup, with
  the user's go-ahead. This replaces waiting for a second repo to ask.
- **G6 Trigger eval.** A case where a natural request loads the new skill, and the
  nearest neighbouring skill still loads for its own request. When the neighbour is
  in another plugin, the case goes in the cross-plugin suite.
- **G7 Replace the original.** The harvest's report names the local skill the kit
  version replaces, for the repo to delete once it has the release. Record the
  listing size **after** (the user's `/context` again) in the PR.

**Not built yet** (`docs/plans/skill-promotion.md`): the cross-plugin suite G6 needs
(step 2.3) and the scan that flags a replaced local skill until it's gone (step 2.2).
Until both land, stop at the proposal, **even when the user says yes**: record it as
**proposed**, waiting on those two steps, and don't write the skill. CLAUDE.md says
the same.

A second repo showing the same need is extra evidence for G1 and G3. It isn't
required.

## 3. The proposal

One proposal at a time, in chat (it names repos, so never in a tracked file):

```markdown
**Proposal: <plugin>:<name>** (<workflow | guidance>)
- **What it does:** <two lines>
- **G1 Origin:** <each repo, with the line, the local skill, or the request and its date>
- **G2 Scope:** <how it meets both conditions>
- **G3 Profile lines:** <the lines it would read; new ones marked "new">
- **G4 Nearest kit skills:** <each, and why this isn't a section of it>
  **Local skills:** <per repo, or "none">
  **Description:** <n> characters. **Listing before:** <ask the user>
- **Trial plan (G5):** <the second stack, and where>
- **If yes:** its own PR, one skill, with G5 to G7 in the test plan (once the gate's
  last steps can run: see section 2)
```

The user answers yes, no, or not yet. Yes: build it in its own PR (one new skill per
PR), or, while section 2 says to stop at the proposal, keep it **proposed** with
`waiting-on:` naming the plan steps and the user's yes recorded in a `#` note. No:
**declined**, with their reason. Not yet: **deferred**, with what they're waiting
for and a date.

## 4. Record it

In `.harvest-ideas`, one block per idea that isn't taken (repo names are fine there):

- `repos:` lists **every** repo where the idea came up, by folder name, however it
  came up: a candidate line, a local skill, a request the user made in a session
  (add a `#` note with the date and which of these it was). An idea raised three
  times once counted zero repos because two of the three weren't candidate lines.
- `waiting-on:` says what has to happen, and `review-by:` when to look again. Write
  both for a proposed or deferred idea: the scan brings it back on that date. The
  scan only flags a block with neither a date nor a `bar:`, so it won't catch a
  missing date on a block that has a bar: check it yourself.
- Optional: `bar:` (a repo count) and `match:` (a case-insensitive `grep -E` pattern
  for another repo's candidate line). The scan reports new matches as more evidence;
  the format is in `scripts/harvest-scan.sh`'s header.
- A declined idea's block is deleted, and a `#` comment keeps the reason, so the
  next harvest doesn't sort it again.

Then report the decision for each candidate line, per repo, as section 6 of the skill
describes, with the reason or the condition next to every `declined` and `deferred`.
The repo's line carries only the status: what a deferred line waits on, and its
date, stay in this file and in that report.
