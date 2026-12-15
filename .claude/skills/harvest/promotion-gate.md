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
| **Proposed** | A new-skill candidate passed G1 to G4, and the user hasn't decided yet | `deferred` (waiting on that) |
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

In order. Failing G1, G2, G3, or G5 means "stays local": **declined**, with that step
as the reason. G4 has a third outcome (a section of an existing skill: **taken**),
and a failed G6 case means fixing the description and running it again. G1 to G4
are evidence you gather and put to the user as a proposal (section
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
  - Record the draft description's length in characters, and **which of its
    plugin's descriptions shorten to pay for it**, so the plugin's line in
    `scripts/description-budgets.tsv` stays level. Raising that number instead is
    the user's call: say what it would rise to and ask in the proposal. The
    plugin's listing cost is measured later, when the build starts (G7), so the
    before and after bracket this skill and nothing else.
- **G5 Second-stack trial.** A headless trial run (CLAUDE.md, **Before opening a
  PR**, step 3) on a stack that differs from the origin's, with the profile lines
  from G3 already in the trial's profile (a headless run can't edit files under
  `.claude/`). Prefer a throwaway repo in the scratchpad. Use a throwaway worktree
  of a second-stack source repo only when the behavior needs that repo's setup, with
  the user's go-ahead. This replaces waiting for a second repo to ask.
- **G6 Trigger eval.** A case where a natural request loads the new skill, and the
  nearest neighbouring skill still loads for its own request. When the neighbour is
  in another plugin, the case goes in the cross-plugin suite (`evals/` at the repo
  root; `scripts/run-evals.sh cross-plugin`).
- **G7 Replace the original, and measure.** The harvest's report names the local
  skill the kit version replaces, for the repo to delete once it has the release.
  The PR records the plugin's listing cost **before** and **after**:
  `claude --plugin-dir plugins/<plugin> plugin details <plugin>`, run from this
  repo when the build starts and again with the new skill written, prints its
  "Always-on" tokens (the names and descriptions it adds to every session) and each
  skill's share. It reads the working tree and needs no session. The whole
  listing's size in a real repo comes from `/context`, run there headless
  (`claude -p "/context" --model <model> --no-session-persistence </dev/null`, and the
  same with `/skill-doctor` for each skill's use: no model call, no cost, on 2.1.332).
  It changes nothing there, but it starts a session, so that repo's `SessionStart`
  hooks run: read its settings first, and ask the user if there are any. Run it when
  the question is whether descriptions are being dropped, not for every skill, and on
  a 200k-token model too: `claude-haiku-4-5` is one, the `haiku` alias isn't. The
  output's **Tokens** line gives the window.

Every step can run now. G7 is followed up by the scan: it flags the local skill a
covered candidate line names, until the repo deletes it or trims it (section 4), and
any local skill with the name of a kit skill the repo loads, until it's deleted or
renamed.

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
  **Description:** <n> characters, paid for by shortening <which descriptions, by how much> (or: the plugin's budget would rise to <n>, which needs your yes); its plugin's listing cost is measured when the build starts
- **Trial plan (G5):** <the second stack, and where>
- **If yes:** its own PR, one skill, with G5 to G7 in the test plan
```

The user answers yes, no, or not yet. Yes: build it in its own PR (one new skill per
PR). No:
**declined**, with their reason. Not yet: **deferred**, with what they're waiting
for and a date.

## 4. Record it

In `.harvest-ideas`, one block per idea that isn't taken (repo names are fine there;
the full format is in `scripts/harvest-scan.sh`'s header):

- `[<name>]` opens the block, and `change:` says in one line what the kit would
  gain. The scan prints it when the idea comes due.
- `repos:` lists **every** repo where the idea came up, by folder name, however it
  came up: a candidate line, a local skill, a request the user made in a session.
  An idea raised three times once counted zero repos because two of the three
  weren't candidate lines.
- **Notes go on their own lines, starting with `#`**, inside the block: for each
  repo, how it came up and when, and **the candidate line it came from** (`KC-<n>`,
  or the date and first words of an older line). When the idea is later taken or
  declined, each of those lines gets that decision too (section 6 of the skill):
  otherwise it stays `[deferred]` in its repo, waiting on nothing.
- `waiting-on:` says what has to happen, and `review-by:` when to look again. Write
  both for a proposed or deferred idea: the scan brings it back on that date. The
  scan only flags a block with neither a date nor a `bar:`, so it won't catch a
  missing date on a block that has a bar: check it yourself.
- Optional: `bar:` (a repo count) and `match:` (a case-insensitive `grep -E` pattern
  for another repo's candidate line). The scan reports new matches as more evidence;
  the format is in `scripts/harvest-scan.sh`'s header.
- A declined idea's block is deleted, and a `#` comment keeps the reason, so the
  next harvest doesn't sort it again.

**Local skills the scan flags** get a decision too, at the same harvest:

- `⚠ local skill <name> has the name of <plugin>:<name>, which the repo enables`: a
  duplicate, loaded twice. Tell the user to delete it in that repo once it has the
  kit's version (or rename it, if it's a different thing that happens to share the
  name). The flag stays until it's gone.
- `⚠ local skill <name>: the kit took it (KC-<n> [covered kit#<PR>])`: the original
  of something the kit now holds, under whatever name. Tell the user to delete it
  once the repo has that release, or to trim it to what only that repo needs. The flag
  stays until it's gone, or, for a trimmed one, until you list it as
  `trimmed: KC-<n> <why>` (below), once you've read that the general part is out. An
  older `project-only:` entry doesn't settle it: replace it. (This is why a
  covered line that names a local skill keeps the path when it shrinks.)
- `● local skill <name>: no harvest has decided it`: read it, and sort it like any
  candidate (section 1). Then add its name to
  `.harvest-state/<repo id>.local-skills` in the main clone (the flag prints the path,
  relative to it; from the harvest's worktree, write it by absolute path), one name per
  line with the decision after it, and it isn't flagged again: `project-only: <why>`
  for one that's only that repo's (a deploy procedure, a conventions skill),
  `trimmed: KC-<n> <why>` for what's left of one the kit took (the ID is the covered
  line's; a later take needs its own ID added), or
  `proposed: <idea name>` for kit material, with its block in `.harvest-ideas` as
  for any proposal. Nothing has to be written in the consuming repo for this.

Then report the decision for each candidate line, per repo, as section 6 of the skill
describes, with the reason or the condition next to every `declined` and `deferred`.
The repo's line carries only the status: what a deferred line waits on, and its
date, stay in the ideas file and in that report.

## 5. At every harvest

Two standing checks, whatever the candidates were:

- **Get the usage and listing numbers:** `/skill-doctor` and `/context`, run headless
  (section 2, G7) in the consuming repos, or in the reference repo (the kit's own
  enables too few plugins for its numbers to mean much). A
  kit skill that never runs is evidence for folding it into another or removing it.
  Put it to the user; nothing is removed on usage numbers alone. A skill that ran
  in a repo with no such work (a database skill where there is no database) may
  have loaded for the wrong request: the second time it shows, it gets an eval
  case for a request that must not load it. "Never used" undercounts a local
  skill followed from its text in the session that wrote it.
- **About 30 days after a promoted skill ships,** report where it ran and whether
  the local original it replaced is gone.
