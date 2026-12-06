# Plan: promoting new skills into the kit

Status: **active** from the PR that adds this file (2026-12-05); no step started.
Tick a step's checkbox and add its **Progress log** row in the PR that completes it.
Phase 0 has no PR of its own: its ticks and results land in step 1.1's PR.

Build it with `kit-dev:work-step`: one step per PR unless a step says otherwise,
following CLAUDE.md's **Before opening a PR**.

## 1. Why

Lessons for existing skills flow into the kit well: a harvest takes most of them from
one repo's evidence. **New skills don't.** An audit on 2026-12-05 (the harvest PRs, the
deferred-ideas file, every consuming repo's Kit candidates and local skills, and the
session transcripts still on disk) found:

1. **The two-repo bar measures recurrence, not quality.** The three skills harvests
   have produced were each written from one repo's material. The "second repo" was a
   loose match each time (once, a roadmap's intention to adopt a tool). It added delay
   and no content.
2. **Ideas enter faster than they leave.** In the kit's first 8 days, 13 ideas were
   deferred and 2 met the bar. A deferred idea has no owner, no date, and no next
   step: it comes back only if a regex matches a line in another repo.
3. **"New" lumps three kinds together**, and the bar is applied to all of them: a
   general workflow, guidance that has no home skill, and something specific to one
   framework. Only the first is a skill decision.
4. **The bar fails on its own terms.** One idea was built as a local skill in one
   repo, requested in the kit's own session, and raised again in a third repo, and
   still counted zero repos: the evidence list is kept by hand, and neither a spoken
   request nor a local skill deleted on adopting the kit counts. Another idea was
   listed as "not taken yet" in two harvest PRs and never reached the ideas file.
5. **Capture depends on the user asking.** `wrap-up` ran 0 to 2 times per repo;
   `work-step` mentions it only "if the session is ending". Candidates exist because
   the user asked "any new skill candidates?" in each repo.
6. **Promotion doesn't finish.** A skill the kit took still has its local original in
   the repo it came from, which still runs the local one. Both load when names match,
   and the docs don't say which the model picks. Nothing tracks the duplicate.
7. **The kit had no written scope**, so guidance outside the dev-loop workflows could
   be neither taken nor declined.
8. **Bloat has a real mechanism.** Claude Code gives the skill listing 1% of the
   context window and drops descriptions, least-invoked first, past that (docs:
   "Skill descriptions are cut short"). `/context`, `/doctor`, and `/skill-doctor`
   show the listing's size, its biggest contributors, and each skill's use.

## 2. Goals

- A general, useful skill reaches the kit from **one** repo's evidence, when it passes
  a gate that tests quality directly.
- A skill that belongs in one repo stays there, with the reason written down.
- Every candidate gets a decision at the harvest that reads it. Nothing waits without
  a named condition and a review date.
- Capturing an idea doesn't depend on the user remembering to ask, or to ask twice.
- A promoted skill replaces its local original.
- The kit's listing cost is checked each time a skill is added.

## 3. Constraints

- Everything in CLAUDE.md's **Before opening a PR** still applies to each step.
- No consuming-repo names in this plan, commits, or PRs.
- The user approves each promotion proposal before a skill is written, and each
  change in a consuming repo before it's made.
- One new skill per PR.

## 4. The promotion gate

A harvest first sorts each candidate that names no existing skill:

| Kind | Path |
|---|---|
| **A workflow** an agent runs (steps, checks, a stopping point) | The gate below |
| **Guidance** (a rule, a trap, a design check) | A section of an existing skill if one fits. Otherwise the gate, as a guidance skill |
| **Specific to one framework or library** | Declined: it stays a local skill or a profile quirk |

The gate, in order. A proposal records the evidence for G1 to G4 and goes to the user;
G5 to G7 happen on the branch. Failing a step means "stays local", declined with that
reason.

- **G1 Origin.** It comes from work that happened: an incident, a local skill in use,
  or the user's request during real work (D2). Not speculation.
- **G2 Scope.** It fits the scope in CLAUDE.md (step 1.1).
- **G3 Generality.** Draft the profile lines it needs. Every repo fact must become a
  profile line of a *kind* other repos have. A step that only works with one
  framework fails the gate.
- **G4 Overlap and cost.** Compare with every kit skill's description: extend one
  instead if it fits. List each source repo's local skill of the same name or
  purpose: the origin's own is the one G7 replaces, and one in another repo is more
  evidence to merge in, not a failure. The proposal records the listing size
  *before*: the user runs `/context` in the repo from step 0.2 (it's an interactive
  command) and passes on the Skills row. The size *after* is recorded on the branch,
  with G5 to G7.
- **G5 Second-stack trial.** A headless trial run (CLAUDE.md step 3) on a stack that
  differs from the origin's, with the profile lines from G3 already in the trial's
  profile (a headless run can't edit files under `.claude/`). Prefer a throwaway
  repo in the scratchpad with a small profile. Use a throwaway worktree of a
  second-stack consuming repo only when the behavior needs that repo's setup, with
  the user's go-ahead and its profile seeded before the run. This replaces waiting
  for a second repo to ask.
- **G6 Trigger eval.** A case where a natural request loads the skill, and the nearest
  neighbouring skill still loads for its own request (step 0.3 settles how).
- **G7 Replace the original.** The harvest's report names the local skill the kit
  version replaces. Once step 2.2 lands, the scan flags it until it's gone.

A second repo showing the same need is extra evidence for G1 and G3. It's no longer
required.

## 5. Phases

### Phase 0: Before changing the rules (no kit PR)

- [ ] **0.4 first: it doesn't wait on 0.1.** One-time sweep of local session
  transcripts for skill ideas that were said and never written down. The audit only
  counted keyword matches and sampled them; this reads each match and adds any idea
  that's in neither the ideas file nor a candidate line. Transcripts are deleted
  after 30 days by default, and the earliest sessions go first. Results go to the
  gitignored ideas file only.
- [ ] **0.1** Apply the cleanup patches from the last harvest, and run a cleanup for
  the sources that still have older-format lines, so candidate lists are accurate.
- [ ] **0.2** Measure the listing: `/context` in a repo with every kit plugin enabled.
  Record the Skills row here.
- [ ] **0.3** Experiment: one eval case that loads two plugins through the case's
  `plugins:` list (documented, no example) and grades which skill fired. If it
  doesn't work, G6 grades the new skill's trigger only, and the plan says so.

### Phase 1: The rules

- [ ] **1.1 Scope in CLAUDE.md.** A kit skill is a workflow or guidance that holds on
  any stack once the profile supplies the facts, and that came from real work.
  Engineering guidance beyond the dev loop (API error handling, service health) is
  in scope (D1) on the same terms.
- [ ] **1.2 Harvest skill.** Replace the two-repo row with the sort and the gate (in a
  supporting file: the skill is near its length limit). Every candidate is decided:
  taken, declined with a reason, proposed to the user, or deferred with a condition
  and a review date. Record every repo where an idea came up, a spoken request
  included.
- [ ] **1.3 Template and everything that repeats it.** `deferred` becomes "waiting on
  a condition the harvest named". A candidate for a new skill names it
  (`new: <plugin>:<name>`) and points to the local skill if one exists. The same
  meaning and format are stated in `kit-dev:wrap-up`, `kit-dev:project-profile`,
  CLAUDE.md ("waiting on evidence from more repos"), the README, and the headers of
  `harvest-scan.sh` (which counts deferred lines toward a bar) and
  `harvest-cleanup.sh`: change them together, and add parser and scan cases for a
  `new: <plugin>:<name>` target. Decide the version level in review (D4).
- [ ] **1.4 Capture.** `work-step` gets a step before the PR: record any lesson, and
  any procedure that would work in another repo with different facts, as a Kit
  candidate. `wrap-up` says to record each lesson in "exactly one place": reword
  that rule with one named exception, a portable procedure, which is a local skill
  *and* a candidate that points to it. `wrap-up` updates a line `work-step` already
  wrote instead of adding a second (its existing rule for open candidates). Add an
  eval case; run `kit-dev`'s suite.

### Phase 2: The scripts

- [ ] **2.1 Ideas file.** `waiting-on:` and `review-by:` keys; `bar:` and `match:`
  become optional. The scan and the session-start status list ideas past their
  review date. Cases and `prove.sh`, as for any script change.
- [ ] **2.2 Duplicates.** The scan flags a local skill that shares a name with a kit
  skill, and a local skill no harvest has decided: one with no candidate line
  pointing to it that isn't on that source's list of project-only skills, which the
  harvest keeps in `.harvest-state/` (a repo-only deploy skill is listed once and
  never flagged again).

### Phase 3: The backlog, through the gate

One proposal at a time, each its own PR if approved. Suggested order:

- [ ] **3.1** Backend guidance (API error boundaries; health checks and long-lived
  database pools): one guidance skill or two, decided at G4.
- [ ] **3.2** A debugging routine.
- [ ] **3.3** An authorization test matrix (a local skill exists; the trial is on a
  different framework's policies).
- [ ] **3.4** Tool-driven mutation testing: likely a section of `review-tests`.
- [ ] **3.5** Test-only switches that fail closed: likely a section of `work-step`.
- [ ] **3.6** Test-evidence reports (restore to the ideas file first).
- [ ] **3.7** `mutate.sh`'s post-restore command: decide on merit, as a script option.
- [ ] **3.8** Give the remaining deferred ideas their condition and review date:
  writing e2e tests for a change, pruning dead code (prototype locally first), two
  read-only agents, and guardrail hooks.

### Phase 4: Review after shipping

4.1 and 4.2 are standing rules for every harvest, so they have no checkbox.

- **4.1** At each harvest, ask the user for `/skill-doctor` and `/context` output
  from the consuming repos (or the repo from step 0.2). Both are interactive, and
  the kit's own repo enables only two plugins, so its numbers say nothing about the
  rest. A kit skill that never runs is evidence for folding it into another or
  removing it. The user decides; nothing is removed automatically (D6).
- **4.2** About 30 days after a promoted skill ships, report where it ran and
  whether its local original is gone.
- [ ] **4.3 README, last.** Once Phases 1 to 3 are in, bring the README up to date
  with what was actually built, not with this plan: **How the kit learns** (the sort,
  the gate, one repo's evidence being enough, capture in `work-step`), the
  **Plugins** table (each promoted skill should already be there from its own PR:
  check), and **Principles** if the scope statement changed what the kit claims.

## 6. Decisions

- **D1 (2026-12-05, user):** backend design guidance is in scope.
- **D2 (2026-12-05, user):** the user's own request during real work is enough origin
  for a proposal. The trial and the eval are what keep a repo-only skill out, so they
  stay required.
- **D3:** the two-repo count is no longer a gate. It's extra evidence.
- **D4:** no new candidate status. "Proposed" exists only inside a harvest. Whether
  rewording `deferred` is a minor or major `kit-dev` bump is settled in 1.3's review.
- **D5:** usage comes from `/skill-doctor`, not a new script.
- **D6:** no skill is removed on usage numbers alone.

## 7. Order

0.4 → 0.1 → 0.2 and 0.3 (either order) → 1.1 → 2.1 (before 1.2: the harvest can't
write a condition and a review date until the scan reads them) → 1.2 to 1.4 (one PR
if it stays small; 1.3 and 1.4 change `kit-dev`) → 2.2 → Phase 3 in its listed order
→ 4.3 last, when the rest is done, so the README describes what exists. 4.1 and 4.2
apply from the first harvest after 1.2.

## 8. Progress log

| Date | Step | PR | Notes |
|---|---|---|---|
