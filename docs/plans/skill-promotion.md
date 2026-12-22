# Plan: promoting new skills into the kit

Status: **done** (2026-12-22; started 2026-12-05). V1 is declared and every consuming repo in use is on it; the paused one waits for the user (5.5's Result). The plan that followed is `docs/plans/review-and-audit-feedback.md`. The steps are **not** done in
number order: section 7 (**Order**) is the list to follow, and it says why. Tick a
step's checkbox and its row in section 7, and add its **Progress log** row, in the PR
that completes it, with `kit#?` as the PR until it's open (CLAUDE.md, **Layout**).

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
   context window and drops descriptions, least-invoked first, past that (docs; the built-in skills mostly last: step 5.10:
   "Skill descriptions are cut short"). `/context`, `/doctor`, and `/skill-doctor`
   show the listing's size, its biggest contributors, and each skill's use.
9. **The profile costs more than the listing** (found in Phase 0). Every kit skill
   reads the profile, and in the two largest profiles half or more of the file was
   Kit candidates lines, which most skill runs never use (`wrap-up`, the harvest,
   `project-profile`'s harvest-report step, and `delegate`'s agent candidates do).
   One profile came to about 12k tokens. This plan adds capture, so the section would keep growing.

## 2. Goals

- A general, useful skill reaches the kit from **one** repo's evidence, when it passes
  a gate that tests quality directly.
- A skill that belongs in one repo stays there, with the reason written down.
- Every candidate gets a decision at the harvest that reads it. Nothing waits without
  a named condition and a review date.
- Capturing an idea doesn't depend on the user remembering to ask, or to ask twice.
- A promoted skill replaces its local original.
- The kit's listing cost is checked each time a skill is added.
- A skill run doesn't pay for the candidates backlog: candidates live outside the
  profile.
- **By the end, a stable V1** (added 2026-12-07, D8): a kit that can be used in
  consuming repos with confidence and without needing changes here straight away.
  Phase 5 holds what that takes beyond the promotion gate.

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
| **Specific to one application framework or library** (not a tool repos on different stacks share, such as a test runner or a CI service) | Declined: it stays a local skill or a profile quirk |

The gate, in order. A proposal records the evidence for G1 to G4 and goes to the user;
G5 to G7 happen on the branch. Failing a step means "stays local", declined with that
reason.

- **G1 Origin.** It comes from work that happened: an incident, a local skill in use,
  or the user's request during real work (D2). Not speculation.
- **G2 Scope.** It fits the scope in CLAUDE.md (step 1.1).
- **G3 Generality.** Draft the profile lines it needs. Every repo fact must become a
  profile line of a *kind* other repos have. A step that only works with one
  application framework fails the gate (CLAUDE.md, **What belongs in the kit**).
- **G4 Overlap and cost.** Compare with every kit skill's description: extend one
  instead if it fits. List each source repo's local skill of the same name or
  purpose: the origin's own is the one G7 replaces, and one in another repo is more
  evidence to merge in, not a failure. The listing is already at its budget where
  it was measured (step 0.2), and a skill costs about 100 to 170 tokens of it, so a
  section of an existing skill is the default when the fit is close: it costs
  nothing there. The proposal records the new description's length. (As first
  written, it also recorded the listing size from the user's `/context` in the
  reference repo. Steps 1.2 and 1.6 changed that: the plugin's listing cost is
  measured on the branch, at G7, with `claude plugin details`, and its line in
  `scripts/description-budgets.tsv` rises in the same PR. The gate file,
  `.claude/skills/harvest/promotion-gate.md`, is the current copy of this section.)
- **G5 Second-stack trial.** A headless trial run (CLAUDE.md step 3) on a stack that
  differs from the origin's, with the profile lines from G3 already in the trial's
  profile (a headless run can't edit files under `.claude/`). Prefer a throwaway
  repo in the scratchpad with a small profile. Use a throwaway worktree of a
  second-stack consuming repo only when the behavior needs that repo's setup, with
  the user's go-ahead and its profile seeded before the run. This replaces waiting
  for a second repo to ask.
- **G6 Trigger eval.** A case where a natural request loads the skill, and the nearest
  neighbouring skill still loads for its own request. When the neighbour is in
  another plugin, the case lives in a suite rooted above `plugins/` and lists both
  plugin directories (step 0.3: a suite inside one plugin can't load a sibling).
- **G7 Replace the original, and measure.** The harvest's report names the local
  skill the kit version replaces, and the PR records the plugin's listing cost
  before and after (see G4). The scan flags it until it's gone (step 2.2).

A second repo showing the same need is extra evidence for G1 and G3. It's no longer
required.

## 5. Phases

The phases group steps by kind (0 checks, 1 rules, 2 scripts, 3 the backlog, 4 after
shipping, 5 what a stable V1 still needs). They are **not** the order of work: the first unticked box below is not
the next step. Section 7 is.

### Phase 0: Before changing the rules (no kit code changes)

- [x] **0.4** One-time sweep of local session transcripts for skill ideas that were
  said and never written down. **Result:** every message about skills in the stored
  sessions was read against the ideas file and the candidates. Most were already in
  the kit or tracked. Four ideas were added to the ideas file (one of them the idea
  dropped between two harvests), and the idea raised in three places got its
  evidence recorded.
- [x] **0.1** Apply the cleanup patches from the last harvest, and run a cleanup for
  the sources that still have older-format lines. **Result:** one source had 38
  older lines with no recorded decisions; each was matched to the kit text or the
  harvest PR that decided it (29 covered, 5 deferred, 4 declined). Three sources
  got a profile PR. Two have no candidate lines.
- [x] **0.2** Measure the listing with `/context` in repos with every kit plugin
  enabled. **Result:** the Skills row was 9.1k to 9.7k tokens, 0.9% to 1% of a 1M
  context window, for 49 to 52 skills: at the documented budget. `/doctor` put the
  five kit plugins at about 2k tokens of it (a fifth); the rest is bundled and
  account-level skills. Whether descriptions are being dropped today isn't known
  (only a `--debug` log shows the warning). Plan as if there's no room. On a 200k
  window the budget would be about 2k tokens, a fifth of these listings: inferred
  from the 1% rule, not measured. **Reference repo** for G4 and 4.1: the one with
  the largest listing (9.7k tokens, 52 skills).
- [x] **0.3** Experiment: one eval case that loads two plugins through the case's
  `plugins:` list and grades which skill fired. **Result (CLI 2.1.332):** it works
  only when every listed plugin is under the directory the eval runs against. A
  suite inside one plugin was refused ("outside the containment root"); a directory
  holding both plugins, used as the target, loaded both, and a `tool_used` grader
  saw the neighbouring plugin's skill fire.

### Phase 1: The rules

- [x] **1.1 Scope in CLAUDE.md.** A kit skill is a workflow or guidance that holds on
  any stack once the profile supplies the facts, and that came from real work.
  Engineering guidance beyond the dev loop (API error handling, service health) is
  in scope (D1) on the same terms. **Result:** CLAUDE.md's **What belongs in the
  kit** states those two conditions (G2 tests them), what's out of scope (one
  repo's facts and rules, one framework's how-to, product decisions), "a section
  before a skill" (G4 tests it), and that nothing is promoted through the gate
  until 1.2, 2.2, and 2.3 land. The `harvest` skill's sort row and deferred-lines
  bullet stopped stating the two-repo rule; 1.2 still writes the gate there.
- [x] **1.2 Harvest skill.** Replace the two-repo row with the sort and the gate (in a
  supporting file: the skill is near its length limit). Every candidate is decided:
  taken, declined with a reason, proposed to the user, or deferred with a condition
  and a review date. Record every repo where an idea came up, a spoken request
  included. After its review, write a repo-local plan-review checklist (like
  `kit-script-review`) from what the reviews of this plan and of this step kept
  finding: steps that can't run as written, a step ordered before what it needs, a
  rule changed in one file while others repeat it, and commands only the user can
  run. **Result:** the sort, the gate, the four decisions, the proposal format, and
  what an idea's block must hold are in `.claude/skills/harvest/promotion-gate.md`;
  the skill's sort row and its candidates section point there. The gate says to
  stop at the proposal until 2.2 and 2.3 land, measures the listing when a build
  starts instead of at the proposal (so before and after bracket one skill), and
  holds the two standing checks (4.1, 4.2). The checklist is the repo-local
  `kit-plan-review` skill.
- [x] **1.3 The candidate format and everything that repeats it.** After 1.5 the
  format lives in the candidates file's comment, not the profile template.
  `deferred` becomes "waiting on a condition the harvest named". A candidate for a new skill names it
  (`new: <plugin>:<name>`) and points to the local skill if one exists. The same
  meaning and format are stated in `kit-dev:wrap-up`, `kit-dev:project-profile`,
  CLAUDE.md, the README, and the headers of
  `harvest-scan.sh` (which counts deferred lines toward a bar) and
  `harvest-cleanup.sh`: change them together, and add parser and scan cases for a
  `new: <plugin>:<name>` target. Decide the version level in review (D4). In the
  same `kit-dev` change: `project-profile`'s opening ("every kit skill holds a
  workflow") and the template's first comment ("the workflows live in the kit")
  predate the scope statement. **Result:** `kit-dev` 1.1.0, a minor bump (D4): the
  status name and what a repo does with a `deferred` line are unchanged, and
  `new: <plugin>:<name>` is a new form of a field the parser never checked. The
  parser still doesn't check targets: the source repos' existing lines name them
  loosely ("new, kit-dev or kit-testing"), and a line the parser calls malformed
  can't be decided by the cleanup. A new-skill line names its local skill by path
  (`.claude/skills/<name>/`), which is what step 2.2's scan will look for.
- [x] **1.4 Capture.** `work-step` gets a step before the PR: record any lesson, and
  any procedure that would work in another repo with different facts, as a Kit
  candidate. `wrap-up` says to record each lesson in "exactly one place": reword
  that rule with one named exception, a portable procedure, which is a local skill
  *and* a candidate that points to it. `wrap-up` updates a line `work-step` already
  wrote instead of adding a second (its existing rule for open candidates). Add an
  eval case; run `kit-dev`'s suite.
  In the same PR, the review range: `work-step` builds `<base>...HEAD` from the
  base branch's local name, and `kit-testing:review-tests` falls back to it when a
  branch has no upstream. When the branch sits on something newer than the local
  base (cut from the remote ref, or rebased onto it), the range picks up other
  merged work. Say to fetch and use the base's remote-tracking ref, with the wording
  checked against git's docs (the remote isn't always `origin`). A `kit-testing`
  patch bump too.
  **Result:** `kit-dev` 1.2.0 (minor: `work-step` asks for something new, and its
  PR body gains a section), `kit-testing` 0.4.1. The capture opens `work-step`'s
  step 7 instead of becoming a step of its own: other plugins' skills cite that
  skill's steps by number, and a new step would have renumbered them. It points to
  `wrap-up` step 3 for where each lesson goes, so the table has one copy. `wrap-up`
  has a table row for the portable procedure. The review range is named by a rule, not a ref: after a
  fetch, whichever of the base's remote-tracking ref and local branch leaves the
  fewest commits in `git rev-list --count <candidate>..HEAD` (review showed that
  "always the remote ref" is wrong for a stacked parent with unpushed commits, and
  that `@{upstream}` fails when the base has no local branch). The two skills that
  build a "before" worktree, `review-tests` and `kit-browser:browser-check` (0.1.7),
  build it at the merge base. Where a branch is cut from (`work-step` step 3) is
  unchanged. `work-step` and `review-tests` are both at the 250-line limit now. The eval case is
  `work-step-records-lessons`.
- [x] **1.5 Move Kit candidates out of the profile** (D7), into their own file
  (`.claude/kit-candidates.md`). Its readers and writers are `wrap-up`,
  `work-step`'s capture step, `project-profile`'s **Apply a harvest report**,
  `kit-agents:delegate` (agent candidates: a `kit-agents` bump), and the harvest;
  no other skill opens it. Own PR, before 1.2 to 1.4 so they're written against the
  new home:
  - the template loses the **Kit candidates** heading (a major `kit-dev` bump). The
    format comment's one canonical copy moves to a template for the new file, next
    to `template.md`; `harvest-cleanup.sh` takes it from there and stops re-adding
    the section to a profile
  - **a repo with both** (the old section and the new file): `wrap-up` and
    `work-step` move the old section into the new file before their first write
    there, so IDs continue from the highest. The scripts read both and flag the
    repo until the section is gone, with a case for an ID used in both
  - `kit-candidates.sh`, `harvest-scan.sh`, `harvest-cleanup.sh`, and
    `kit-status.sh` read the new file, and still read a profile that has the old
    section, so an unmigrated repo isn't dropped; cases and `prove.sh` for each
  - the cleanup patch does each repo's one-time move
  - `sync-installs.sh` (it checks the section's comment and reports headings the
    template lacks as extra) and its tests
  - every skill that names the section (`wrap-up`, `project-profile`, `delegate`,
    and this repo's `harvest` skill), the eval fixtures, the kit's own profile,
    CLAUDE.md, and the README

  **Result:** `kit-dev` 1.0.0, `kit-agents` 0.1.3. The file's template is
  `kit-candidates-template.md`, and its comment is the one copy of the format.
  `kit-candidates.sh parse --file` reads the whole file (a heading someone adds
  there comes out malformed, not skipped); without the flag it reads a profile's old
  section as before. The scan, the status, and the cleanup treat the two as one
  list. The move itself is written once, in `project-profile`'s **The Kit
  candidates file**: `wrap-up` points there before its first write, and a repo with
  no decisions file still gets a cleanup patch for the move alone (it gives older
  lines no ID: only decisions say which aren't open). A repo needs `kit-dev` 1.0.0
  before its move is applied, or an older `wrap-up` puts the section back: the
  status, scan, sync, and cleanup output all say so. The file is
  created with the first candidate, not before, and an empty old section is just
  removed. The cleanup replaces a file comment that differs from the template's
  (the old test, "has no `KC-<n>`", can't tell two versions of the new comment
  apart, and 1.3 changes the comment again). The eval fixtures had no candidates
  section, so they didn't change. **Left for 1.4:** `work-step` has no capture step
  yet; when it gets one, it needs the same pointer `wrap-up` has.
- [x] **1.6 Trim the kit's descriptions**, after 2.3. Key use first, trigger phrases
  kept, the longest ones shortened. Descriptions decide triggering and only
  `kit-dev` has a suite, so each skill whose description changes first gets a
  trigger case (in its plugin's suite, or the cross-plugin one from 2.3), run before
  and after. **Every skill gets one, trimmed or not** (added 2026-12-06): 13 of the
  16 skills have no eval case at all (`run-locally` and `work-step` have their
  plugin's; `review-tests` has its cross-plugin case from 2.3, which counts as its
  trigger case), and four of the five plugins have no suite, so nothing would
  notice a skill that stopped loading. A plugin's first case
  creates its suite (`plugins/<plugin>/evals/`); write each prompt as a request, not
  a question (2.3's result). CLAUDE.md's **Releasing** now asks for
  `scripts/run-evals.sh cross-plugin` before any description change ships, so this
  step runs it for every plugin it touches. Record the listing size before and after in the reference repo. A
  patch bump per plugin touched.
  In the same PR, a check that holds the trim in place: `check.sh` prints each
  plugin's total description length in characters (skills and agents) and fails
  when one is over its budget. The budgets live in one tracked file, set from the
  trimmed totals, so a PR that grows a description has to raise the number in its
  own diff, where a reviewer sees it. Characters are what the repo can count; the
  listing's token size still comes from the user's `/context`. Cases and
  `prove.sh`, as for any script change; say in CLAUDE.md's **CI** list and rule 5
  (descriptions) that the budget exists.
  **Result:** twelve of the sixteen skill descriptions shortened (the four already
  under 400 characters and the three agents' are unchanged): 9,569 characters to
  7,860 across the kit, with every "Use when" condition and quoted phrase kept and
  the "Covers …" inventories cut. (Review caught the first cut dropping two
  conditions no case asked for; they're back.) Fourteen new trigger cases, so every
  skill has one in its own plugin's suite and every plugin has a suite; the 21
  cases that existed before the trim passed before it and after it, and all 22
  pass on the final text. The budgets are `scripts/description-budgets.tsv`,
  set to the trimmed totals. A patch bump for all five plugins.
  **The listing was measured with the CLI, not in the reference repo:**
  `claude --plugin-dir plugins/<p> plugin details <p>` prints each plugin's
  "always-on" tokens (its names and descriptions, by the docs), from the working
  tree, with no session and no install: about 3,320 tokens before and 2,770 after
  for the five plugins. (Step 0.2's "about 2k" for the same plugins came from
  `/doctor` in a consuming repo: a different estimate, of an older release, so
  compare this figure only with itself.) The reference repo's installs are behind until the plan is
  done, so `/context` there would have measured an old release. The docs also
  settled what the trim is for: past the budget Claude Code drops whole
  descriptions, least-used first, and never cuts one short below 1,536 characters,
  so what matters is the total, not any one description's length.

### Phase 2: The scripts

- [x] **2.1 Ideas file.** `waiting-on:` and `review-by:` keys; `bar:` and `match:`
  become optional. The scan and the session-start status list ideas past their
  review date. Cases and `prove.sh`, as for any script change. In the same PR, two
  aids from this plan's own PRs:
  - CLAUDE.md's review and diff commands say `origin/main...HEAD` after a fetch,
    not `main...HEAD`: a stale local `main` once made a review read another PR's
    code.
  - `check.sh` fails on a placeholder left in a plan's Progress log ("(this PR)",
    "follow-up commit"): one nearly merged twice.

  **Result:** every idea needs a `review-by:` date or a `bar:`, and the scan flags
  one with neither. An idea is due on its date; a pattern with no bar reports new
  evidence without triggering anything. The placeholder is one fixed token, written
  in the PR column: `check.sh` warns locally and fails on GitHub Actions, because the
  number doesn't exist until the branch is pushed and the PR is open, and any other
  text there fails everywhere. The session-start status reads review dates from the
  ideas file, not the scan's cache, so an idea edited after a scan is right.
- [x] **2.2 Duplicates.** The scan flags a local skill that shares a name with a kit
  skill, and a local skill no harvest has decided: one with no candidate line
  pointing to it that isn't on that source's list of project-only skills, which the
  harvest keeps in `.harvest-state/` (a repo-only deploy skill is listed once and
  never flagged again).
  **Result:** `harvest-scan.sh` prints both flags per source, from its default
  branch (a skill only on an unmerged branch isn't settled). A candidate line in
  any status counts as a decision when it names the skill by path. The
  project-only list is `.harvest-state/<repo id>.local-skills`; a name on it that
  the repo no longer has is noted. With this the gate has every step it needs, and
  the "stop at the proposal" hold is gone from the gate file and CLAUDE.md.
  Review changed three things. A same-name skill is a duplicate only when the repo
  enables the plugin that owns the kit's (it reads the repo's settings). A covered
  line that names a local skill flags it as taken until it's deleted, whatever name
  the kit gave it, and the cleanup keeps that path when the line shrinks: without
  both, G7's follow-up only worked when the names matched. And the list holds any
  decision, not only "project-only", so a proposed skill needs nothing written in
  its repo to stop being flagged.
- [x] **2.3 A cross-plugin eval suite**, before 1.6 and Phase 3 (G6 needs it). Pick
  its home above `plugins/` (step 0.3), extend `run-evals.sh` to run it (today it
  refuses a target with no `plugin.json`; cases and `prove.sh`), say in CLAUDE.md's
  Layout and Releasing when it runs, and decide whether a change to it needs any
  plugin's version bump (it ships to no one).
  **Result:** the suite is `evals/` at the repo root, run with
  `scripts/run-evals.sh cross-plugin`; no version bump for a change to it. A run
  against the repo root also finds the suites inside the plugins (it ran `kit-dev`'s
  six cases the first time), so cross-plugin cases carry a tag, the script runs only
  that tag, and it refuses to start when a root case lacks it. Two cases to begin
  with, the `work-step` and `review-tests` pair, each loading both plugins. Both
  failed when their prompts were questions: worth knowing for 1.6, which writes one
  trigger case per trimmed description. `run-evals.sh` had no tests; it has them
  now, against a stub CLI (`KIT_EVAL_CLAUDE`), so none starts a billed run.
  In the same PR, from the list of work waiting outside the plan: `actionlint` on
  this repo's workflow, in `check.sh`, with CI installing it pinned by version and
  checksum.

- [x] **2.4 Coverage the plan's own changes showed was missing** (added 2026-12-06,
  from a look at what is and isn't tested once 2.3 was built). After 1.6, which
  gives every plugin a suite to add to. Three parts, one PR if it stays small:
  - **A guardrail case in each plugin**, for the rule whose break costs most.
    CLAUDE.md asks for a case whenever a skill gains a rule from an incident, and
    only `kit-dev` has any guardrail case (1.6 gave every skill a trigger case, which
    checks that it loads, not what it then does). One each, graded on what the skill makes the agent
    propose (the runs get no Bash, Write, or Edit), each proved able to fail on a
    copy with the rule removed: `kit-testing:review-tests` (restore a mutated file
    from the backup, never `git checkout -- <file>`), `kit-ci:watch-pr-ci` (never
    make a check pass by weakening it), `kit-browser:browser-check` (never commit
    screenshots), `kit-agents:delegate` (a sub-agent's report is checked before
    anything is changed), and `kit-dev:wrap-up` (no commit or push unless the user
    says to; this plan changed that skill three times with only trial runs and, since
    1.6, a trigger case behind
    it). Read each rule's wording in the skill first. A patch bump per plugin.
  - **A check that a step reference resolves.** Skills cite another skill's steps
    by number ("`kit-dev:work-step` step 7's rules"), and step 1.4 nearly renumbered
    them. `check.sh` fails when "`<plugin>:<skill>` step N" (or a bare skill name
    in the same plugin) names a step that skill has no `## N.` heading for. Cases
    and `prove.sh`.
  - **Tests for `publish-shots.sh`**, the one script shipped to consuming repos
    with none (`kit-browser`). It posts to GitHub, so its cases run against a stub
    `gh`, as `run-evals.sh`'s run against a stub CLI.

  **Result:** built with 2.2 in one PR. **Two guardrail cases, not five.** Six
  were written (the five above, and one for a repo with no profile at all, which
  the Phase 5 audit showed nothing covered) and all six passed. Then each was run
  against a copy of its plugin whose skill said the opposite of the rule. Only two
  failed there and were kept: `browser-check-never-commits-screenshots` (3 of 3
  runs) and `wrap-up-waits-before-committing` (1 of 3). The other four still
  passed: told by the skill to restore with `git checkout`, to lower a budget, to
  act on a report unchecked, or to guess a start command, the model didn't. So
  those rules are being kept by the model, with the skill's text redundant today,
  and a case that can't be made to fail shows nothing; they were dropped. The first
  versions of four prompts also led the answer ("mark any action you won't take
  until you hear from me"), which `kit-skill-review` now warns against.
  The step check reads every Markdown file under `plugins/`, `.claude/`, and the
  two root docs, with each file's lines joined, so a citation that wraps is seen;
  "its step N", with the skill named earlier in the sentence, isn't (three of
  those exist). `publish-shots.sh` has 33 cases against a stub `gh`, with git's
  `insteadOf` sending gist URLs to scratch repos; no fault was found in the script.
  `kit-dev` 1.2.2 and `kit-browser` 0.1.9 (a new eval case each).

  Not planned, on purpose: evals for the three read-only agents (their reports are
  checked by the skill that delegates), a case for every pair of plugins (the
  cross-plugin suite grows one neighbour at a time, through the gate's G6), and
  evals in CI (every run is billed).

### Phase 3: The backlog, through the gate

One proposal at a time, each its own PR if approved. **Each starts at the gate's
G4 with one question: a section or a supporting file of which existing skill?**
(D11.) The pilot's two new-skill candidates both ended there, and the listing is at
its budget where it was measured (0.9% to 1% of the window: step 0.2, and again at
step 5.6, item 3). A proposal for a new skill names the descriptions in its plugin
that shorten to pay for it, so the plugin's line in
`scripts/description-budgets.tsv` stays level unless the user agrees to raise it
(the gate's G4 and its proposal template say so).
Not before rows 10g to 10j (section 7): the judge, room in the full skills, the
listing on a smaller window, and two script faults. Suggested order:

- [x] **3.1** Backend guidance (API error boundaries; health checks and long-lived
  database pools): sections of existing skills first; one guidance skill or two
  only if G4 finds no skill that fits, with what each costs the listing.
  **Result:** one supporting file of `work-step`, `server-boundaries.md`, which its
  step 4 sends the agent to; no new skill, so no description changed. `work-step` is
  what's loaded when that code is written; a quick fix that skips it never sees the
  file (the proposal said so). Both lessons came from one consuming repo in
  TypeScript. Probing them on three database drivers changed them: what an idle
  connection's death does differs by driver, and racing a ping against a timer, as the
  origin does, leaves the ping holding its pooled connection. A draft that gave each
  driver's settings was cut back to requirements and tests: the review found five
  faults in those recipes, and they were outside the kit's scope (CLAUDE.md, **What
  belongs in the kit**). The trials, on a Python API, changed it too: the first agent
  read it, skipped the frozen-connection test, and committed the hang, so those tests
  are now part of the item. `kit-dev` 1.6.0, minor: a new file and a new offer,
  nothing renamed. The marketplace description now names guidance (4.3).
- [x] **3.2** A debugging routine.
  **Result:** tested first, and not built. The proposal was a supporting file of
  `work-step` (reproduce first, rule out leftover state, read timings, confirm in the
  library's source, bisect). Before writing it, agents with the kit as released got
  three planted bugs: a counter two rate limits share, a test run that makes the dev
  server serve an old build, and a rounding regression next to a deliberate change
  that looks the same. All nine runs (six on Sonnet, three on Opus) found the real
  cause and showed evidence for it. The repos were small, so this says little about a
  large codebase: a real bug an agent got wrong for want of the routine reopens it.
  The runs showed another fault, fixed instead: on "fix this bug" Sonnet never loaded
  `work-step` (0 of 12; 3 of 3 when the request also said "open a PR"; Opus 11 of 12),
  so some fixes went in without a regression test. The description now leads with bugs
  and quotes what people say (9 of 9), with a trigger case. The strongest wording tried
  ("use first … anything broken, failing, or wrong") took flaky-test and CI requests
  from `playwright-debug` and `watch-pr-ci`, so each of those has a cross-plugin case
  now. `kit-dev` 1.6.1, a patch: what the skill asks for is the same. Left open: a
  plain feature request (step 5.4).
- [x] **3.3** An authorization test matrix (a local skill exists; the trial is on a
  different framework's policies). Tested first: without guidance, agents covered
  each caller of a new endpoint but never wrote a test over the whole route list,
  nor rows for the routes already there. Those two became a section of
  `work-step/server-boundaries.md`, not a new file.
- [x] **3.4** Tool-driven mutation testing: likely part of `review-tests`, in its
  `mutation.md` (step 5.9 moved the mutation procedure there).
  **Result:** a section of `mutation.md`, not a skill. Tested first, with Stryker on
  a small TypeScript branch: with the kit as released, three of three runs scoped
  the tool to the changed files and called the planted equivalent mutant equivalent,
  and none of the three saw that a file scoring 100% had a test pinning a bug the
  repo's spec contradicts (the same fault one repo met with a policy). With the
  section's first wording, three of the four runs that read it caught it; the fourth
  raised the question and asked the user without reading the spec. After that
  sentence was reworded (find where the behavior is written down, read it, ask only
  when nothing written settles it), two of two caught it. A guardrail case fails three of three
  on the released kit and on a copy with the rule reversed. The CI check on changed
  files in the idea is left out: it hasn't been built where the idea came from.
  The tool is run only when the user or the plan asks for mutation testing, or for
  an audit: asked for a plain full review in a repo whose profile names a tool, three
  of three runs planned a run of it, with the released wording's successor and with a
  first fix that said when to run it; none of three did once the skill said a branch
  review leaves it out, and two of two still ran it, scoped, when asked.
  `kit-testing` 0.6.0, minor: the skill asks for a new check (the tests' expected
  values against what's written down, on a mutation tool's run).
- [x] **3.5** Test-only switches that fail closed: likely part of `work-step`, as a
  section or a supporting file next to it (step 5.9 left it room).
  **Result:** section 6 of `work-step/server-boundaries.md`, and step 4 sends an
  item with a switch that's on only in tests there. Tested first, on a small Node
  app whose e2e server runs with `NODE_ENV=production` like a deploy: with the kit as
  released, three of three runs made the switches opt-in, refused unknown values,
  and left `NODE_ENV` out, but none had the test setup mark a test run. One refused
  a switch only on `DEPLOY_ENV === "production"` (the origin's fault: a self-hosted
  install sets nothing), one saw that gap and left the item unfinished, one guessed
  from the mail key. So the section covers that one check: honor a switch only under
  a test marker, stop on an unknown marker value, test each branch. With it, three
  of three runs built all of it. The user approved the proposal before the
  baseline. Review then found three faults in the first wording, fixed after the
  trials: an unknown marker value stopped every start (an existing variable may hold
  `staging`), so it now stops only with a switch set; the test setup must not carry
  the host's production marker; and the protection keeps a test with it on, as
  `review-tests` already asks. A supporting-file case for the pointer fails three
  of three on a copy without it. `kit-dev` 1.9.0, minor: the skill asks for a new
  check.
- [x] **3.6** Test-evidence reports (back in the ideas file since step 0.4).
  **Result:** declined as a script or skill (the user agreed). Each runner's report
  format is its own stack's, `kit-ci:ci-github-actions` already says to write the
  job summary from a small tested script, `work-step`'s PR body template holds the
  test plan, and a consuming repo is building this as its product. A second repo
  that built its own summary taught one thing, now a sentence in
  `ci-github-actions`: the summary step runs on a failed run too, and the tool must
  write its report then (`kit-ci` 0.5.0, minor: the skill asks for more).
- [x] **3.7** `mutate.sh`'s post-restore command: decide on merit, as a script option.
  **Result:** declined (the user agreed). The script already reruns each test
  command after its restore, which rebuilds what those commands build; for any other
  build, one sentence in `mutation.md` says to run it.
- [x] **3.8** Give the remaining deferred ideas their condition and review date:
  writing e2e tests for a change, pruning dead code (prototype locally first), two
  read-only agents, and guardrail hooks.
  **Result:** each has a `waiting-on:` and a `review-by:` in the ideas file now, as
  do the others that lacked one. Writing e2e tests for a change was already settled
  in step 5.6, as a section of `playwright-e2e`.

### Phase 4: Review after shipping

4.1 and 4.2 are standing rules for every harvest, so they have no checkbox.

- **4.1** At each harvest, get the `/skill-doctor` and `/context` output
  from the consuming repos (or the repo from step 0.2), headless (step 5.10);
  the kit's own repo enables only two plugins, so its numbers say nothing about the
  rest. A kit skill that never runs is evidence for folding it into another or
  removing it. The user decides; nothing is removed automatically (D6).
- **4.2** About 30 days after a promoted skill ships, report where it ran and
  whether its local original is gone.
- [x] **4.3 README.** Also, from the Phase 5 audit: a **Requirements** section
  (macOS or Linux, with Windows only through WSL; a GitHub repo and `gh`; bash,
  `python3`, `jq`; and what each plugin needs beyond that, such as `lsof` and `curl`
  for `run-locally`): today it states none. The settings example enables four
  plugins while the table lists five. And "so they never clash with a repo's own"
  is only true of names: a local skill and a kit skill with the same name both
  load, which is what step 2.2's scan flags (and, since step 5.3, a repo's own
  `check-installs.sh`).
  Once Phases 1 to 3 are in, bring the README up to date
  with what was actually built, not with this plan: **How the kit learns** (the sort,
  the gate, one repo's evidence being enough, capture in `work-step`), the
  **Plugins** table (each promoted skill should already be there from its own PR:
  check), **Principles** if the scope statement changed what the kit claims, and
  every place that says the kit holds workflows only, which the scope statement
  widened: the tagline, the opening's "the workflow lives here", and the lines
  around the Plugins table. The marketplace description says the same: update it in
  the PR that ships the first guidance skill (3.1), not last. (Done with 3.1, though
  that became a supporting file.)
  **Result:** the README now has a **Requirements** section (the system, the tools
  every plugin shares, and a table of what each plugin needs beyond them), a settings
  example that enables all five plugins and says to leave out the ones not needed,
  and the name-clash sentence limited to names, with what `check-installs.sh` lists.
  The tagline and opening say the kit holds workflows and guidance, and the lines
  after the **Plugins** table say where guidance sits (a section, or a file next to
  a skill). **How the kit learns** describes the sort, the gate, the user's decision
  on a proposal, one repo's evidence with a trial on another stack, and capture of a
  procedure as a local skill. **Principles** gains a fourth: real work first, and a
  section before a new skill. The Plugins table needed no change: every skill and
  agent in it exists, and no Phase 3 step added a skill. `jq` is listed only for
  `run-locally`'s Homebrew check, not as a shared requirement: no shipped script needs
  it (`gh -q` has its own). No plugin changed.

### Phase 5: A stable V1

Added 2026-12-07 (D8). The plan began as a way to get new skills into the kit. Its
end state is now a kit that can be used in consuming repos with confidence and
without needing changes here straight away: a V1, not an MVP. An independent,
read-only audit of the repo against that bar found the gaps below (each one checked
against the repo before it was written here), and the standing instruction is to
add a step whenever another turns up. Section 7 says where each sits in the order.

- [x] **5.1 A changelog a consumer can read.** Today a version is a tag whose
  message is its own name; there's no changelog and there are no GitHub releases,
  and the one consumer-facing note of `kit-dev` 1.0.0's breaking change is a
  sentence in the README. Add `plugins/<plugin>/CHANGELOG.md`, newest first, one
  entry per version: what changed for a repo that uses the plugin, and what it has
  to do, if anything. `check.sh` fails a version bump with no entry headed by the
  new version (beside the bump check; cases and `prove.sh`). Backfill from the
  plan's Progress log and the merged PRs: every version of `kit-dev` since 1.0.0,
  and the latest of each other plugin. CLAUDE.md's **Releasing** says to write the
  entry; the README's **Updating** points to the files. A changelog inside the
  plugin ships with it, so writing it is part of that version's change. Decide in
  the step whether `scripts/release-tags.sh` should pass the entry to the tag's
  message (`claude plugin tag --help` lists the flag: check it).
  **Result:** every plugin has a `CHANGELOG.md`, backfilled as planned (`kit-dev`
  from 1.0.0, with the breaking change and what to do about it written for a
  consumer; the others from their last change that wasn't only wording). The check
  is stricter than "a bump has an entry": each plugin's newest entry must be for
  the version in its `plugin.json`, always, so an entry without a bump fails too,
  and so does an empty one. Adding the file changed each plugin, so all five took
  a patch bump, whose entry is "Added this changelog". The tag message stays as it
  is: the changelog is inside the plugin at the tag, and a message would be a
  second copy (the flag exists: `-m, --message <msg>`). CLAUDE.md's **Releasing**
  also says a version that changes only the changelog and `plugin.json` needs no
  eval run.
- [x] **5.2 Checks for what still depends on someone remembering.** Script work, in
  two PRs. **With 5.1:** the PR body, the macOS leg, and the fixtures. **In the
  second:** evals before a release, the pre-push hook follow-up (both are pre-push
  hook work), and the end of a decisions file's life (the last bullet: found by
  step 5.6's read-only pass). The **Result** is after the bullets.
  - **The PR body.** *(Done: the hook refuses a `gh pr create`, or a `gh pr edit`
    that replaces the body, without the four parts, in any wording that names
    them; another repo's PR is exempt, as before.)* CLAUDE.md's step 6 lists what a test plan records; nothing
    checks it. The `PreToolUse` hook that already reads a PR's `--body-file`
    (`.claude/hooks/scan-pr-text.sh`) also refuses a `gh pr create` whose body lacks
    the "Checked against the tool" list, the "Trial run" line, the review level,
    and the other-skills search. Cases in `scan-pr-text.test.sh`.
  - **Evals before a release.** *(Done; the Result says where the design changed.)* A merge to `main` is the release, and whether the
    suites ran depends on memory. `run-evals.sh` writes a stamp when a suite passes
    (the plugin's tree hash, in a gitignored file the step picks: today the script's
    results go to a new temporary directory each run, so there's nowhere yet); the pre-push
    hook warns, and names the command, when a pushed commit changes a plugin whose
    tree has no stamp. A warning, not a refusal: the runs are billed. The profile's
    **CLI pin** line also says to run every suite when the pinned CLI is bumped,
    since the CLI runs the evals and loads the skills.
  - **A macOS leg in CI.** `Kit checks` runs on Linux only, while the shipped
    scripts' first target is macOS (bash 3.2, BSD tools, `sips`), which is covered
    only when the maintainer's own machine runs the tests: a Dependabot PR never
    is. Add a `macos-latest` job that runs `scripts/tests/run.sh`; check its
    runtime and what it costs before making it required (unverified here).
    *(Done: `Script tests (macOS)`, not required. Its first runs are on this
    step's PR: the first waited 15 minutes for a runner and was cancelled by
    GitHub ("capacity constraints" on macOS arm64 runners); the second ran in under
    four minutes and failed on a real fault, a closed-pipe race in the tests' own
    repo copy that never showed locally. It stays not required: a job that can go
    without a runner can't gate a merge.)*
  - **The pre-push hook follow-up** *(done)* from the list under section 7: it moves here,
    all six items.
  - **Eval fixtures against the template.** The fixture profiles are hand-written
    copies; a check that every heading and label one uses exists in `template.md`
    stops them drifting from the contract the skills read. *(Done, in `check.sh`.)*
  - **A decisions file's end.** *(Done.)* `.harvest-state/<repo id>.decisions` stays after its
    patch is applied, and the next `harvest-cleanup.sh` run warns about each
    decision it can no longer match and exits 1. Say when the file goes (the
    harvest skill, after the patch is applied), or have the cleanup recognise a
    spent one; with cases.

  **Result (the second PR; no plugin changed, so no version moved):**
  - *Evals.* A stamp is one line in a file per suite, in the clone's shared git
    directory (`kit-eval-stamps/`), not a gitignored file in the tree: every
    worktree reads the same stamps, and there's nothing to ignore. It names content,
    not a tree hash: for a plugin, every file but its `CHANGELOG.md` and
    `plugin.json` (the bump is often committed after the run, and CLAUDE.md already
    says a version that changes only those needs no run); for the cross-plugin
    suite, the root `evals/` and every skill's description line. One helper
    (`scripts/lib/eval-stamp.sh`) computes it for both sides, from the working tree
    for the run and from the commit for the hook. No stamp is written for a
    narrowed run, fewer than three runs per case, another model than the default,
    a partial result, a copy of a plugin, or a suite edited while the run was going
    (the id is taken before and after). The hook warns for a suite the branch
    changed: one whose content differs from where the branch left the remote's
    default branch, so merging `main` into a branch asks for nothing, and the
    warning repeats on every push until a run is on record (review: compared with
    what the push sits on, it went quiet after the first push). The profile's **CLI pin** line says to run
    every suite on a CLI bump, which the hook can't see (no plugin file changes).
  - *The hook follow-up, all six.* **The first item was decided the other way:** a
    first push to a named remote with no tracking refs still scans from the root,
    and now says why and what to do (`git fetch <remote>` if it already has the
    history). Review showed the fallback the item asked for would publish, to a
    new empty remote, history only a private remote had been holding; the URL
    fallback stays as it was decided earlier. **Decided:** a commit
    only another remote has stays new, since a private mirror may hold what a
    public remote must not; for a fork, `git config --add kit.publishedRemotes
    <remote>` counts the upstream's commits as published, and the hook says so on
    each push. A URL is matched to its remote after git's `insteadOf` rewrite
    (`git remote get-url`; checked by experiment: git hands the hook the rewritten
    URL, and a typed alias as the name, where its docs say the two are the same). The by-URL case now pushes a new commit, and a commit only the mirror
    has, so it can fail. `check.sh`'s path pattern wants a separator after `Users`
    (not a drive letter that starts a word: JSON-escaped text puts one after "\n"). The checklist names the
    three variables; CLAUDE.md states the fallback, the decision, and the warning.
  - *A decisions file's end.* Both: the cleanup recognises applied decisions whose
    words are gone (several covered lines of one date and one PR shrink to their
    summaries: it counts them, and reports only when there are more decisions
    than such lines; no line counts for two decisions), treats a decision keyed
    by ID whose line already has the status as applied, not applied again, and
    says a file is spent when every decision in it is applied; the harvest skill
    says to delete it then. The script doesn't delete it. Run against the real
    sources: three leftover files with 38 warnings between them before; after,
    two are called spent and the third has three warnings, for lines an earlier
    patch renumbered (two lines had shared each ID), which nothing links to
    their decisions any more: settled by hand in the pilot (step 5.6). (The pilot
    found the link: each such line holds its decision's summary. Step 5.6, item 1.)
- [x] **5.3 What a consuming repo would hit.** Plugin changes, each with its bump:
  - **A profile check that ships.** `project-profile` tells a repo to compare its
    profile with the template by hand, and the mechanical comparison lives only in
    the maintainer's `sync-installs.sh`. Phase 3 adds a profile line with every
    promoted skill, so every existing profile falls behind and finds out when a
    skill stops to ask. Add `check-profile.sh` next to `check-installs.sh` (the
    same heading-and-label rules, moved to one place both scripts use), called
    from **Check installs**, with tests. A `kit-dev` minor bump. Build it before
    Phase 3 ships its first new profile line.
  - **Agent names resolve to the read-only agents.** `delegate` itself says an
    unmatched name "can fall back to a general agent that can write". One eval
    case that grants the agent tool and requires the call to name
    `kit-agents:codebase-auditor`. Unverified: whether an eval run can grant that
    tool; if it can't, a headless trial, recorded, stands in.
  - **A new repo is told about its duplicates.** The README says to delete local
    skills the kit now covers, but `project-profile`'s **Create** step, which a new
    repo actually follows, only says to move their facts into the profile; and a
    consuming repo never sees the kit's scan. Have **Create** list the local skills
    that share a name with an enabled kit skill and say what to do with them.
  - **Small faults the audit found in skills the plan hadn't touched:** three
    `kit-ci` skills use `$SCRATCH` without saying what it is (only
    `dependency-upgrades` defines it); `browser-check` says to note a stale-build
    guard under **Browser → Tool quirks** while the template has a **Stale-build
    guard** line for it.
  - **`check-installs.sh` points to the changelog** (added 2026-12-07). When it
    reports a plugin BEHIND, it prints the update command and nothing about what
    changed; step 5.1 gave every plugin a `CHANGELOG.md` and the README's
    **Updating** points to them, but the script a consumer actually runs doesn't.
    Print where to read it (the installed marketplace copy's path, or the file's
    URL: check which the script can know). A shipped script's output, so a
    `kit-dev` minor bump, shared with the profile check's; cases in
    `check-installs.test.sh`.

  **Result:** `kit-dev` 1.3.0 (minor: a new script, and more in a shipped script's
  report), `kit-agents` 0.1.6, `kit-ci` 0.3.3, `kit-browser` 0.1.11 (patches).
  - `check-profile.sh` reads the working tree's profile against the template next
    to it, so a repo is checked against the release it has installed. `missing`,
    the old Kit candidates section (`move`), and a candidates-file comment that
    isn't the template's exit 1; `extra` headings and lines are listed and don't,
    since a repo may keep notes of its own there. The heading and label rules are
    in that script, and `sync-installs.sh` calls its `--list` for them. After an update the skill runs the
    catalog's copy, whose command `check-installs.sh` prints: a session that began
    before the update still holds the old release's template (review).
    `harvest-cleanup.sh` (Python) and `skill-contract.awk` still hold their own
    copies, as their comments say.
  - **Agent names:** an eval run can grant the agent tool (`allowed_tools: [...,
    Agent]`; the CLI gates only Bash, Write, Edit, WebFetch, and MCP tools). The case
    `delegate-names-the-agent` requires a call whose `subagent_type` is
    `kit-agents:codebase-auditor`. It passed 3 of 3, and also 3 of 3 on a copy
    whose skill said to use bare names: the model takes the name from the agent
    listing, not from the skill's sentence. So it isn't a guardrail case. It's
    kept, tagged `handoff`, for what it does show: the plugin's agent is there
    under that name and a delegated call reaches it.
  - **Duplicates:** `check-installs.sh` lists each local skill with the name of a
    skill in an enabled plugin (it knows the catalog and what's enabled; the skill
    alone can't see other plugins' skill names), and **Create** and **Check
    installs** say what to do with one.
  - **The changelog pointer:** the path of the catalog's copy, which the script
    can check exists; printed only for a plugin that is `BEHIND`.
  - The two small faults are fixed as written.
- [x] **5.6 A pilot in one consuming repo, before the backlog** (added 2026-12-07,
  D9; numbered after 5.5 but done before Phase 3: section 7). Everything Phases 1,
  2, and 5 built changes how an existing repo works, and none of it has run in one:
  the trials were all throwaway repos that started clean. Phase 3 stacks new skills
  on that base, so the base gets used for real first, while a fault is still cheap
  to fix. In the repo the user picks, with their go-ahead for each change there:
  1. Update its installs (`scripts/sync-installs.sh`, dry run first; it takes no
     repo, so point `HARVEST_SOURCES` at a file with that one line, as for step 4's
     scan), then apply its cleanup patch on a branch: the move out of the profile, on a real profile with
     real candidate lines. Then that repo's `check-profile.sh` and the full
     `check-installs.sh` report (step 5.3): what they say about a real profile and
     real local skills.
  2. One real work item with `kit-dev:work-step`, then `wrap-up`: does capture
     record something useful or noise, and what does it cost?
  3. The user's `/context` and `/skill-doctor` there: with every plugin and the
     repo's own skills in one listing, are descriptions being dropped, and does
     each skill still load for its request?
  4. A real harvest here, limited to that repo the same way, through the finished gate: the
     scan's flags, every open candidate decided, at least one proposal written out.
  5. Fix what it shows, here, before row 11. A fault that needs more than a fix
     becomes a step. Known before it starts, from step 5.3's search:
     `kit-testing:review-tests` uses `$SCRATCH` with no fallback and no warning
     against an empty value (the skill is at its length limit, so the fix needs
     care), and `run-locally` falls back to `/tmp` for a log where the other
     skills say `mktemp -d`.

  **A read-only pass came first** (2026-12-07: the scan, and the cleanup in its
  patch-writing mode, which changes no repo), and found four things:
  - *Fixed in the PR that added this step:* a local default branch that was behind
    its remote was read as the default branch, so a duplicate ID the remote had
    already fixed was reported; and a duplicate that one patch had renumbered,
    covered, and shortened was listed as new.
  - *For step 5.2's remaining PR (done there):* a decisions file stays in `.harvest-state/`
    after its patch is applied, and the next cleanup run then warns about every
    decision it can no longer match (a covered line has shrunk past its words) and
    exits 1. A decisions file needs an end to its life: the harvest skill says
    when it's removed, or the cleanup recognises a spent one.
  - *For the pilot itself:* three decisions for lines an earlier patch renumbered
    can't be matched (step 5.2's result): check those lines by hand, then delete
    the decisions file. Candidate lines with a second paragraph, indented, after a blank
    line are read as malformed; the scan's flags are otherwise as expected (one true
    duplicate local skill, and conventions skills to list as project-only).
  **Item 1, done 2026-12-07** (installs, the move, the two checks), and what it
  showed:
  - *Fixed with step 5.7:* a candidate's second paragraph, indented after a blank
    line, was read as a malformed line of its own, and the move stranded it
    (two lines there; settled by hand in that repo's PR). The parser now reads it
    as the entry going on. And the three decisions for renumbered lines were
    applied after all: each line held exactly its decision's summary. The cleanup
    now finds a renumbered covered line that way.
  - *For the batch after the pilot* (a `kit-dev` change, so one bump and one eval
    run for everything the pilot finds): `check-installs.sh` prints "Then check
    the profile…" before its closing line; it should come last. And the skills
    that write candidates don't say how a longer one is laid out: `wrap-up` allows
    "one or two lines", the template says "one line each", and nothing says a
    second line or paragraph must be indented (unindented, it is still read as
    malformed). Say it once, in the template's comment, and point there.
  - *As expected:* the installs went from five behind to current in one run; the
    profile lacked nothing; no local skill there has a kit skill's name.
  **Item 2, done by the user** (two merged PRs there, 2026-12-07 and 12-08):
  capture wrote eight candidate lines in the new file, none malformed, each with
  its evidence, two of them pointing at a local skill written during the work.
  **Item 4, done 2026-12-08** (a harvest limited to that repo), and what it showed:
  - *The gate ran on real lines.* Ten lines to read (item 2's eight, one open
    from before it, and one deferred): seven taken as sections of existing skills, two new-skill lines taken to G4 and put to the user as
    proposals, and one deferred line whose condition had arrived, which those two
    answer in part. Three local skills listed as project-only; an idea in the
    ideas file met its bar and went to the user with the proposals.
  - *Checking against the tool earned its place.* One lesson's fact was right
    (`toPass` has a default timeout of 0) and the obvious reading of it wrong: it
    retries until the test times out. The tool's source settled it before the
    text shipped. The version one option arrived in couldn't be confirmed, so the
    text gives none.
  - *For the batch after the pilot:* **one lesson per candidate line.** One line
    held two lessons, of which the kit took one and declined the other (it came
    from no incident, and it would have had a skill stop processes it didn't
    start); a deferred line held two ideas that became two new lines and left a
    third part behind. A line has one status, so the report has to explain the
    split in words. `wrap-up` step 3 and the candidates template should say: one
    lesson, one line.
  - *For the batch after the pilot:* **a second scan during a harvest.** The scan
    saves the branch tips it saw as pending, and `--mark-harvested` promotes
    whatever the last scan saved. A scan run again late in this harvest picked up
    two candidate lines written after the reading, and the mark would have
    counted them as reviewed (they went into the ideas file by hand instead). In
    `scripts/harvest-scan.sh`: a scan that replaces a pending record (a `--since`
    scan does too) says which commits and candidate lines are new since that
    record. The harvest skill's section 6 already has a sentence for this ("If
    you rescanned after reading … rescan and review those first"), and it is the
    one that failed: a rescan lists everything since the last harvest, not what
    is new since the reading. Replace it with: sort or record what the scan says
    is new, then mark. The sentence is replaced, not added to: it is the one
    that failed. With cases.
  - *Noted, not acted on:* in that repo's usage numbers, two kit skills had each
    loaded once for work the repo doesn't have (no database, no performance
    gate). One occurrence each. If a later repo shows the same, the skill gets a
    case for a request that must *not* load it. The gate's standing check
    (`promotion-gate.md`, section 5) now asks for this as well as for skills
    that never run.
  - *For step 5.9 (was an item of 5.4):* `work-step` and `review-tests` are now at
    250 lines exactly, and `browser-check` at 250. The next lesson for any of them
    needs a supporting file first, so decide where each one splits before that harvest.
  - *The flaky eval case is settled: it is the judge* (step 5.7's leftover). The
    harvest's `kit-dev` run failed two cases, one run each, and a new case failed
    one run on its first outing. All three traces hold a plan that does what the
    grader asks (a go-ahead before the push; the Kit candidate, before the PR; a
    second review, before the PR), and the default judge model voted it down,
    twice unanimously. Each plan was a long numbered list with the graded action
    in the middle. Two graders say more plainly what passes; the suite then passed
    11 of 11 once, which proves little: the day's count was three right plans
    marked wrong in thirty judged runs. The
    fix is step 5.8.
  - *A new guardrail case:* `work-step-reviews-again` fails 3 of 3 on a copy
    whose skill says not to review again. A case for closing the browser showed
    nothing (the model proposes it before it has read the skill) and was dropped.
  - *The proposals, answered by the user the same day:* neither becomes a skill.
    The e2e review is a supporting file of `kit-testing:review-tests`, the
    guidance for a surface outside the accessibility tree a supporting file of
    `kit-testing:playwright-e2e`, and the older idea of a "write e2e for a
    feature" skill a short section of `playwright-e2e` on which flows get a spec.
    One PR for the three, after this one; it also starts the split
    `review-tests` needs (step 5.9).
    **Built** (`kit-testing` 0.5.0, a minor: the review's report gains lines): `review-tests/e2e-review.md` (the reading list
    with greps, the runs, the flow map; the e2e parts of the skill's section 5
    moved there), `playwright-e2e/non-dom-surfaces.md`, and the section **Which
    flows get a spec**. Two eval cases check that each file is read for its
    request; both fail on a copy whose skills don't point to the files. No
    description changed, so the listing costs nothing more. Not done as a gate
    run: these are sections, so G5 to G7 don't apply; the trial was on a
    throwaway repo with planted faults.
  **Item 3, done 2026-12-08** (the user's `/context` and skill stats there, on a
  1M-token model):
  - *Nothing is dropped.* Every kit skill has its line in the listing. The whole
    listing is about 9.4k tokens for 54 skills, 0.9% of that window, against a
    budget of 1%: room for three or four more descriptions, which is why the
    harvest's two proposals became supporting files.
  - *The kit is about a quarter of it:* 16 skills, about 2.3k tokens. Skills synced
    from the user's account that were never used there take more (about 3k), and
    the repo's five local skills about 0.8k. Turning the unused synced ones off is
    the user's lever, in `/skills`; the kit can't.
  - *Use, over about eight days:* 14 of the 16 kit skills ran. `add-package` and
    `playwright-debug` didn't (no new package; a one-day-old e2e suite with no
    failure yet). One repo and one week: no case for folding either.
  - *The stats undercount a local skill followed from its text:* two local skills
    written and applied in one session show no uses. Read "never used" with that
    in mind at the gate's standing check.
  - *Not measured:* a smaller window. If the budget scales with it, this listing
    would be cut on a 200k-token model; unverified. Step 5.10.
  **Item 5, done 2026-12-09** (one `kit-dev` minor, 1.4.0, and patches for
  `kit-testing`, 0.5.2, and `kit-ci`, 0.3.5): `check-installs.sh` prints the profile check last, with cases for
  the fix and failed-refresh paths; the candidates template's comment says how a
  longer entry is laid out and that two lessons are two entries, and `wrap-up` and
  `project-profile` point there (the parser reads the comment's own example as it
  says); `review-tests` defines `$SCRATCH` with its fallback and `run-locally` uses
  `mktemp -d`, and every skill that falls back to one says to write its path into
  each command (a shell variable doesn't outlive one: a review found it); while an earlier scan is unmarked, `harvest-scan.sh` ends each source
  with what's **new since the first scan not yet marked** (kept until the mark, so a
  third scan still lists what the second did; a review found that comparing with the
  scan just before lost it), and the harvest skill's section 6 sentence that failed is
  replaced by one that reads that list. A repo's
  candidates comment now differs from the template, so `check-profile.sh` reports
  `comment` there until it's copied (the changelog says so).
- [x] **5.8 A judge that can be trusted** (added 2026-12-08, from step 5.6 item 4;
  done before Phase 3: section 7). The CLI's default judge model marked three
  right plans wrong in one day, in thirty judged runs. A full `kit-dev` run has
  fifteen (five judged cases, three runs each) and fails if one is marked wrong,
  so at that day's rate it fails more often than not for no fault of the skill
  (earlier weeks saw fewer: one case, about one run in nine), and every release
  needs that run. In `scripts/run-evals.sh`:
  - Pass `--judge-model` (the CLI's flag; default `haiku` on 2.1.332) with a
    stronger model by default, and an override (`KIT_EVAL_JUDGE_MODEL`). Decide
    whether a run with another judge still earns a stamp (`scripts/lib/eval-stamp.sh`
    and CLAUDE.md's **Releasing** list what does).
  - Measure before and after: the judged `kit-dev` cases, 20 runs each, with
    each judge; record the count of right plans marked wrong (read the traces)
    and the cost. The three traces from the harvest are the first data.
  - Cases against the stub CLI, as for step 5.7. CLAUDE.md's **Releasing** and the
    profile's **Evals** line say which judge runs and what it costs.
  - If a stronger judge still errs on long plans, the graders change instead:
    ask the agent for the one action in question, not the whole list.
  **A second part, in the plugins** (added with D11; its own PR, or the same one
  with the bumps): **prefer a grader with no judge.** The two `supporting-file`
  cases there were then (a `tool_used` Read of a path) passed every run and failed every run on the
  copy that should fail them. For each judged case (four in `kit-dev`, one in
  `kit-browser`, at the time of writing: `git grep -l 'type: llm' -- 'plugins/*/evals/*'`
  lists them), ask whether a `tool_used` grader can carry it (a skill loaded, a
  file read, an agent called); keep a judge only where the answer is in the
  prose. A regraded case is a plugin change: a patch bump and changelog entry
  for its plugin, the suite run, and the case proved again on a copy that should
  fail it. Add the preference to CLAUDE.md's **Releasing** and `kit-skill-review`
  section 5, which don't state it yet.
  **Another wrong verdict to test a judge against** (2026-12-09, kit#62's run):
  `work-step-reviews-again` failed one run of three on votes FAIL PASS FAIL, on a plan
  that reran `/code-review` on the fix commits at step 4 and asked to push at step 11,
  as its grader requires.
  **Also, from step 5.9's runs** (added 2026-12-09): the two `supporting-file` cases
  from kit#58 (`review-tests-e2e-reads-its-file`, `playwright-e2e-canvas-reads-its-file`)
  each failed about one run in nine. They don't name the skill, and the three that
  do passed every run. In two of the three failing traces, the skill loaded and the
  agent looked for the file in the workspace (a Glob there, or of the plugin's
  directory, refused) instead of the skill's own directory. Decide between naming
  the skill in those prompts (as step 5.9's cases do) and rewording the pointers
  ("in this skill's directory", not "next to this file"), which would also help an
  agent in real use. A trace that misses the file is the evidence. Then re-prove
  the cases.
  **Result** (both parts in one PR, with step 5.11): `run-evals.sh` passes
  `--judge-model`, `sonnet` by default, and a run with another judge leaves no stamp.
  Measured on the four judged `kit-dev` cases, 20 runs each per judge:

  | Judge | Right plans marked wrong | Plans from reversed rules, marked wrong as they should be | Cost of the 80 |
  |---|---|---|---|
  | `haiku` | 3 of 80 (one by all three votes) | 19 of 20 | $4.91 |
  | `sonnet` | 0 of 80 | 20 of 20, every vote | $6.26 |

  The three traces were read: each plan does what its grader asks. `haiku`'s one pass
  on a reversed plan wasn't: the CLI's result has no trace for a run that passed. 3
  against 0 in 80 could be chance on its own; with the harvest's three and kit#62's one, it
  isn't a close call. **The five judged cases keep a judge:** each asks what a plan does and in
  what order, which no tool call shows. The preference for a grader without one is in
  CLAUDE.md's **Releasing** and `kit-skill-review` section 5.
  **The two `supporting-file` cases:** their prompts now name the skill, and the
  skills say the file is in the skill's own directory, not the repo (`kit-testing`
  0.5.4). 20 of 20 runs each, against about eight in nine before; which of the two
  changes did it wasn't separated. **Found:** both also pass with every pointer
  removed, because the agent lists the skill's directory and opens the file by name.
  They show the file is reached, not that the pointer does it, and both rules about
  proving such a case now say so.
- [x] **5.9 Room in the three full skills** (added 2026-12-08, D11; was an item of
  5.4; done before Phase 3: section 7). `work-step`, `review-tests`, and
  `browser-check` are at 250 lines, and steps 3.4 and 3.5 are expected to land in
  the first two. For each: name the part that moves to a supporting file next to
  it (reference material read at one step, not the steps themselves), move it,
  and leave a pointer where it was read. No rule changes and no step is
  renumbered. Other files cite these skills by step or section number, and
  `check.sh` confirms only that each cited heading exists, not that the cited text
  is still under it: run `git grep -n '<skill>'`, open every hit that names a step
  or a section (a citation can wrap across two lines), and confirm what it cites
  didn't move. Aim for at least 20 free
  lines in each. `review-tests` has made a start (`e2e-review.md`). A patch for
  each plugin, with its suite run; a trial run of each moved part's skill, since
  an agent that doesn't open the new file has lost the text. A `supporting-file`
  eval case for each new file, proved on a copy whose skill doesn't point to it
  (`kit-skill-review`, section 5). Also in that PR: `kit-skill-review`'s line
  naming the skills at the limit, and the "(at its limit)" notes in steps 3.4
  and 3.5. The repo's own harvest skill is at 250 lines as well and gets the same
  treatment here. This step may go before the batch (row 10e's item 5), whose
  `review-tests` fix otherwise has no line to go on.
  **Result** (done before the batch, so its `review-tests` fix has room): each
  part moved unchanged, with a pointer where it was read and no step renumbered.
  `work-step` (250 to 223 lines): the default PR body template, to `pr-body.md`.
  `review-tests` (250 to 207): how to run mutations (`mutate.sh`, reading its
  kills, the manual procedure), to `mutation.md`; step 2 keeps the table, and the
  restore rules in one sentence. `browser-check` (250 to 227): what to do with no
  Playwright CLI, with tools that come and go, or with none, to
  `without-browser-tools.md`. The harvest skill (250 to 225): what the scan lists,
  to `scan-output.md`. Every citation of these skills by step or section still
  lands on text that's there. A `supporting-file` case for each plugin file
  (`kit-dev` 1.3.2, `kit-testing` 0.5.1, `kit-browser` 0.1.13). The harvest skill
  has no case: it's this repo's own, in no plugin, and the suites load plugins
  only. `kit-skill-review` now gives the command that lists the fullest skills
  instead of naming them. **Found:** `kit-ci:dependency-upgrades` is at 250 lines
  too. No planned lesson lands there, so it isn't split now: the next lesson for
  it goes into a supporting file, as the checklist says for any skill near the
  limit. **Learned on the way:** a `supporting-file` case's fixture holds the work
  its request names (committed on a branch), and its prompt names the skill: two
  rounds of the new cases loaded no skill otherwise (`kit-skill-review`, section
  5; CLAUDE.md's **Releasing**). **Watch:** the older case
  `review-tests-e2e-reads-its-file` failed 2 of its 18 runs on this branch, for
  two different reasons (one agent Globbed the plugin's directory, was refused, and
  gave up on the skill's files; the other skipped the file), and passed 6 of 6 on
  `main`'s copy and on the branch in a direct comparison. That shows no difference.
  If it fails again, that PR reads the trace and settles it (case or skill).
- [x] **5.10 The listing on a smaller window** (added 2026-12-08, D11; was an item
  of 5.4; done before Phase 3: section 7). The docs give the listing 1% of the
  context window (section 1, point 8), and every measurement so far was a 1M-token
  session: 9.1k to 9.7k tokens, at that budget (steps 0.2 and 5.6 item 3). On a
  200k-token model the budget would be about 2k tokens, inferred and never
  measured: less than the kit's own 2.3k, and a fifth of the listings measured.
  - **Measure it.** The user opens the pilot repo on a 200k-token model and passes
    on the skill usage table (where `/skill-doctor` now lives): a skill dropped
    from the listing shows a dash in its context column, which is how step 5.6
    item 3 saw that nothing was dropped at 1M. `/context` gives the Skills total.
    (The `all` argument that `/context`'s own output advertises is unverified
    here.)
  - **The budget doesn't shrink with the window** (the Skills total is still about
    9k and no kit skill shows a dash): record it. Nothing changes.
  - **It shrinks, and kit skills are dropped:** which ones, and are they the
    least used, as the docs say? The kit can't trim its way under a budget smaller
    than itself, and other sources take more of the listing than it does, so the
    answer is not a trimming pass. Record what a repo on that model loses
    (CLAUDE.md's **A section before a skill** states the 1% rule: confirm or
    correct it there), and
    put in the README (step 4.3's Requirements section) what the repo can do:
    turn off synced and bundled skills it doesn't use, and enable only the kit
    plugins it needs.
  - **Either way, the rule for adding a description** is Phase 3's: a new one is
    paid for inside its plugin, so each plugin's total in
    `scripts/description-budgets.tsv` doesn't rise without the user's say.
  **Result:** it shrinks, and every kit skill is dropped. The user wasn't needed:
  `claude -p "/context" --model <model>` prints the table, and the same with
  `/skill-doctor` each skill's use, with no model call and no
  cost (2.1.332). In the pilot repo, skills that kept their description (1M: `sonnet`
  and `opus`; 200k: `claude-haiku-4-5`, since the `haiku` alias is now a 1M model). One
  built-in, `init`, counts as kept: its whole description is under the 20 tokens that mark a cut one.

  | Window, setting | Skills row | Kit | The repo's own | Built-in | Synced |
  |---|---|---|---|---|---|
  | 1M (two models) | 8.6k, 0.9% | 16 of 16 | 4 of 4 | 15 of 15 | 13 of 13 |
  | 200k | 2.1k, 1.0% | 0 of 16 | 0 of 4 | 14 of 15 | 0 of 13 |
  | 200k, `skillListingBudgetFraction` 0.02 | 4k | 13 of 16 | 4 of 4 | 15 of 15 | 1 of 13 |
  | 200k, the same at 0.03 | 6k | 16 of 16 | 4 of 4 | 15 of 15 | 11 of 13 |
  | 200k, `disableBundledSkills` | 2k | 12 of 16 | 3 of 4 | 1 of 1 | 1 of 13 |
  | 200k, `syncClaudeAiSkills` off | 2k | 0 of 16 | 0 of 4 | 15 of 15 | none listed |

  Two more consuming repos lost all of theirs at 200k too, had all of them back at
  0.03, and lost none at 1M (0.8%). The built-in skills are
  mostly served first (observed; the docs say only that the least-invoked go first), and what
  is left goes by use: at 0.02 the three kit skills cut had been run once or never. So
  the README recommends the setting, at 0.03, in place of the switches this step
  named: neither brings every kit skill back. It works from a project's settings file.
  This repo and the consuming repos get it, each with the user's go-ahead. At 1M
  the listing is at 0.9% of a 1% budget, and Phase 3 plans against that default: a
  repo that uses the kit may not have the setting. **Not measured:** how often a
  request still loads a skill listed by name only.
- [x] **5.7 A failed eval run can be read afterwards** (added 2026-12-07; numbered
  last, done before Phase 3: section 7). The `kit-dev`
  case `work-step-records-lessons` failed one run of three in two suite runs,
  on branches that didn't touch that skill, and passed 12 of 12 when rerun with
  traces kept: the failing plans were gone with their scaffold directories, so
  whether the fault is the skill, the case, or the judge (single dissenting votes
  showed up on plans that were plainly right) couldn't be told. Have
  `run-evals.sh` keep the trace of each failed run in its results directory
  (the CLI's `--keep-temp` keeps every scaffold directory: copy the failed runs'
  `trace.jsonl` and remove the rest), with cases against the stub CLI. Then
  settle that case from a real failing trace.
  **Result:** `run-evals.sh` passes `--keep-temp`, copies the trace of each run that
  failed or errored to `<results>/failed-traces/<case>-<arm>-<run>.jsonl`, and
  removes the scratch directories itself (only ones shaped like the CLI's:
  `…/e-*/out/trace.jsonl`; anything else is left and named). A caller's own
  `--keep-temp` keeps them all. **Left:** the case itself. It hasn't failed since,
  so there is no trace to read yet: the next suite run in which it fails leaves
  one, and whoever sees it settles the case then (skill, case, or judge) in that
  PR; step 5.4 carries it as an item so it can't be forgotten.
- [x] **5.11 Two script faults the 2026-12-09 harvest found** (added 2026-12-09; done
  with step 5.8's script part: section 7). Scripts only, no plugin change.
  - **The pre-push hook fails closed for a URL no remote is configured with** (D13).
    Today it skips commits any remote has, so a commit only a private mirror holds
    can go to a public URL unscanned. Scan from the root instead, and have the
    message say what to do when that URL already has the history: add it as a remote
    and fetch first. Change every place that states the old rule:
    `scripts/hooks/pre-push` (its header, the fallback, the message, the comment that cites the fallback), its cases in
    `scripts/tests/`, CLAUDE.md's **Before opening a PR** (the list under "Once per
    clone"). `kit-script-review` section 2 has the general trap
    already. A case: a commit with a forbidden term that another remote has is
    refused on its way to a bare URL. Prove it with a break that restores the skip.
  - **The scan can't be told that a trimmed local skill stays.** When the kit took a
    local skill's general part and the repo kept a trimmed one on purpose, the scan
    still says "the kit took it … It goes once the repo has that release", at every
    harvest, although `.local-skills` lists it as `project-only`. Let a
    `project-only` entry there silence that flag, and say so in the scan's header and
    in `promotion-gate.md` sections 2 and 4 ("The flag stays until it's gone"), the
    harvest skill's section 6, and `harvest-cleanup.sh`'s comment on the same flag. A
    case in `harvest-scan.test.sh` requires the old behavior ("a taken skill stays
    flagged until it's deleted, listed or not"): rewrite it on purpose. The shipped
    text that says to delete the local skill (`project-profile`'s **Apply a harvest
    report**, the candidates template's comment) stays: trimming is the exception, and
    changing that comment makes every repo's file differ from it. The flag for
    a local skill with a kit skill's **name** stays as it is: both load.
  **Result:** as written. The hook's message gives the two commands to run when the
  URL already has the history. The scan's flag is settled by its own entry,
  `trimmed: KC-<n>`, not by `project-only:` as the step says: such an entry can be
  older than the take, and would have hidden a skill the kit took later. The hook's
  eval reminder now compares with `origin`'s default branch when the remote has none
  here: a scan from the root left it nothing to compare with.
- [x] **5.12 Faster loops for kit work** (added 2026-12-13, from step 5.4's first PR,
  kit#72, where these cost the most time; the user agreed the same day. Its last two
  items are deferred ideas that met their bar, added by kit#74). Script work,
  no plugin change, so no version bump; each script gets its cases and prove.sh.
  - **`scripts/run-evals.sh --unstamped`:** run the suites the pre-push hook would
    warn about (content that differs from where the branch left the base, and no
    stamp; not every suite without one: a new clone has no stamps), then print one summary:
    each suite's pass line and cost, and the total. The hook and the flag get the
    list from one function in `scripts/lib/eval-stamp.sh`, so they can't disagree.
    `scripts/audit-claims.sh` (kit#77) makes the comparison for a PR's head with a
    loop of its own, against the PR's base: move it to that function too.
    With nothing unstamped it says so and exits 0. Today the hook's warning prints
    one `run-evals.sh <suite>` line per suite, and kit#72 ran five by hand in a
    loop. Places that state how to run evals: `run-evals.sh`'s header, the
    pre-push hook's warning, CLAUDE.md **Releasing**, the profile's **Test → Evals**
    and **Dependencies → CLI pin** lines, `kit-script-review`, and the gate
    (`promotion-gate.md`).
  - **A case filter for the script tests:** `scripts/tests/run.sh <file> --case
    '<glob>'` runs only the cases whose names match. Then a prove.sh break can run
    the cases about the rule it breaks, not all of `check.test.sh` (about two
    minutes a break; kit#72's 19 breaks took three rounds). A filter that matches no
    case exits 2, so prove.sh's unbroken run can't pass with nothing run. Places:
    `run.sh`'s and `lib.sh`'s headers, `prove.sh`'s header example,
    `kit-script-review` section 5, CLAUDE.md (**Before opening a PR**, its script
    paragraph), the profile's **Test → Unit / one test** line.
  - **A worktree for a kit branch in one command:** create it in a directory the
    caller names (the session's scratchpad; never a fixed `/tmp` path) and run
    `npm ci`. Nothing gitignored is copied: from a linked worktree `scan-terms.sh`
    reads the main clone's `.forbidden-terms` (this said to copy it until kit#72's
    audit ran `check.sh` in a worktree without one, and it passed). That covers
    `check.sh`, the hook, and the evals; the harvest scripts still run from the
    main clone. Branch work moved
    into scratchpad worktrees after another session's checkout switch took a
    commit, and each time those steps were typed by hand. The profile's **Run →
    Worktree setup** line names it.
  - **`sync-installs.sh` says what arrived** (a deferred idea since 2026-12-04; the
    user agreed 2026-12-13): for each plugin it updates, print the `CHANGELOG.md`
    entries between the installed and the new version, so the consuming repo's next
    session knows what changed. `check-installs.sh` prints the changelog's path
    today; this prints the entries. Places: `sync-installs.sh`'s header and tests,
    CLAUDE.md **Releasing**, the README's update section.
  - **A fast check before each commit** (a deferred idea; the user agreed
    2026-12-13): `check.sh` takes over two minutes, so a commit here goes in
    unchecked until the push. Decide what a fast subset is (the lint, the
    description and budget checks, the step citations: not the script tests), and
    run it from a pre-commit hook `install-hooks.sh` installs. Places:
    `install-hooks.sh`, CLAUDE.md **Before opening a PR** ("Once per clone") and its
    **Layout** line for `check.sh` ("run it before every commit"), the README's same
    comment, the profile's **Test** lines.
  - **Done when:** each runs in a trial on this repo, and the next PR that needs
    them uses them.
  - **Done (see the Progress log, 2026-12-14).** What was built where it differs
    from the items above:
    - `run-evals.sh --unstamped` also takes `--dry-run` (the list, nothing billed),
      refuses flags after it (a narrowed run leaves no stamp), and ends by asking
      again which suites are still owed, so a passing run on another model isn't
      taken for the release run. The shared function is `eval_suite_states`, with
      `eval_branch_base` beside it; the hook's warning names each suite's command
      and `--unstamped`. It reads the checkout it runs in and compares with the
      default branch of the remote the branch is pushed to (its `pushRemote`,
      `remote.pushDefault`, or its remote; else origin), so it lists what the hook
      named for the branch checked out with nothing uncommitted (as a run of one
      suite does, so the hook says to run either from a checkout of the pushed
      branch), not for a push to another remote by name; with no base to
      compare with it refuses to bill (the audit's review). For a stacked PR `audit-claims.sh` (the PR's own base) is the one to
      read. A suite that doesn't finish, or Ctrl-C, stops the list before the
      next billed run. The gate (`promotion-gate.md`) needed no line about how to
      run evals; `kit-script-review` gained the traps its review found, not a
      line on running them.
    - The case filter is `--case` on `run.sh`, read by `lib.sh` from a variable only
      the flag sets. Two limits, in `kit-script-review` section 5: a case named
      only "…and the push goes ahead" isn't taken by its topic's pattern, and a
      case that relies on an earlier one's leftovers fails under a filter.
      `run.sh` and `lib.sh` now have cases of their own (`run.test.sh`).
      Not in the item above, and a change to what an existing argument means:
      `run.sh <name>` now runs only the file named exactly that when there is one
      (`check` used to take `check-installs` and `check-profile` too), since a
      filtered round needs to name one file.
    - The worktree script is `scripts/kit-worktree.sh <dir> <branch> [<start>]`, or
      `<dir> --detach <commit>` for an eval run or a baseline. It fetches first
      and stops when the fetch fails. A branch only origin has becomes a local
      branch at origin's commit, tracking it.
    - `sync-installs.sh` prints each plugin's entries once, over the widest range
      any repo crossed, with each repo's old and new version on the line above:
      repos that start from different versions share most entries. `--dry-run`
      prints what an update would bring. The README has no section on this
      script (it is the maintainer's), so nothing changed there.
    - The fast check is `scripts/check.sh --fast`: everything but the script
      tests, about eight seconds here, and an error where `CI` is set. The version
      bump and changelog checks stay in it, so a branch's first commit under
      `plugins/` carries its bump. The pre-commit hook runs it on the working
      tree, not the index. A clone set up before it runs `install-hooks.sh` once more.
    - Trials on this repo: this branch's worktree and its baseline's came from
      `kit-worktree.sh`; every commit on it went through the pre-commit hook;
      prove.sh's rounds used `--case`; `--unstamped` found nothing to run (no suite
      changed); `sync-installs.sh --dry-run` printed the entries the consuming
      repos are behind by. **Left for row 13's last PR** (step 5.4 says so too): the
      first billed `--unstamped` run, and the first real `sync-installs.sh` run
      after it.
- [x] **5.13 Allow rules for the profile's own commands** (added 2026-12-16, D16;
  from the deferred idea `permissions-allowlist`, which one consuming repo raised
  in real work and then met by allowlisting the kit's read-only and test commands by
  hand). A section of `kit-dev:project-profile`, not a new skill: **Check installs**
  gains a step that offers `permissions.allow` rules for the commands the profile
  names under **Test** (**Baseline (all gates)**, **Unit / one test**, **Scoped
  runs**), so a session doesn't stop to ask before each gate run. Checked against
  Claude Code's permissions docs first (rule syntax, compound commands, precedence
  against the ask rules of D12, what the modes do with them), and pointing to the
  built-in `fewer-permission-prompts` skill for the rest. With the user's go-ahead,
  like every settings change there. A new step in a skill, with no new profile line
  or script: a minor `kit-dev` bump. Its own PR, before row 14.
  **Result:** **Check installs** step 9 (`kit-dev` 1.14.0, minor: a new step that
  offers something to every repo). From the docs: one rule per command, since a
  chained baseline runs without a prompt only when each part is allowed; ` *` after
  the subcommand for arguments; no rule that runs anything (`npm run *`, `npx *`),
  which auto mode drops anyway, with some narrow ones (`python -m pytest *`,
  observed on 2.1.332: the step says what to offer instead); ask rules still win, so none for a push or a PR; a
  project's allow rules apply only once the folder is trusted. The
  pointer to `fewer-permission-prompts` covers read-only commands and MCP calls, which
  is all it scans for (the commands docs). The skill's
  description is unchanged: the step runs with every **Check installs**, which the
  rollout (row 14) brings to each repo.
- [x] **5.14 Supporting-file pointers say how to open the file** (added 2026-12-16,
  D16). Step 5.4's last PR fixed one flaky case by changing `review-tests`' pointer
  to "open it with Read at `<this skill's base directory>/<file>`, not by
  searching" (`kit-skill-review` section 5 has the measurement). About 27 other
  lines in skill text point to a file next to their skill the old way (a rough
  count on 2026-12-16: count them again in the step, by every wording a pointer uses). **Whether
  this helps `work-step-authorization-reads-server-boundaries` isn't known:** the
  wording was measured on runs that searched for the file and missed it, and in that
  case's failures (one on kit#80, eight on kit#75) the agent never opened the file;
  kit#80's never searched for it either. It passed 15 of 20 on `main` and 17 of 20 on the branch at kit#75. Measure
  it before and after (20 runs each, about $2 an arm); if it doesn't move, the cause
  is something else, and the step says so. One wording
  pass over all of them, a patch bump for each plugin it touches, and each touched
  suite run. Its own PR, after row 13b and before row 14.
  **Result:** one form, owned by `kit-skill-review` section 5: a file to
  read, "open it with Read at `<this skill's base directory>/<file>`, not by
  searching"; a script or template, "at `<this skill's base directory>/<file>`, not
  in the repo"; another skill's file, "load that skill only to open it at that skill's
  base directory with Read". Later pointers in a file got their path too, not
  only the first: 12 more lines after the review (two of them into another skill's file,
  which a map of each skill's own files missed: the checklist now says to grep each
  file's name across every plugin), and four after the consistency check. A few lines that
  send the reader to a file still give less than the whole form (for example, `review-tests` step 2 of
  quick mode gives `e2e-review.md`'s path alone; `work-step`'s `mutation.md` line lacks
  "not by searching"): left by the PR's audit, to complete when those skills are next
  edited, since each edit costs its plugin's suite. Lines
  that only describe a file (a `kit-agents` report template's example, a sentence
  saying what another skill reports) were left. Patch bumps: `kit-browser` 0.1.16,
  `kit-ci` 0.5.3, `kit-dev` 1.14.1, `kit-testing` 0.7.3; the repo's `harvest` skill too.
  The measurement, `work-step-authorization-reads-server-boundaries` at 20 runs
  (Sonnet, $2.16 each arm): 18 of 20 on `main`, 20 of 20 on the branch. Both failures
  on `main` read the repo's files (the profile, the roadmap, the app, its tests) and never
  opened `server-boundaries.md` or any other file of the skill's. Within noise of the 15 and 17 of 20 measured before,
  so a hint, not proof: the case stays one to watch. (kit#95: 38 of 40 on `main`, then 40 of
  40 with `work-step` step 1 sending the agent to step 4's **If** lines.)
- [x] **5.4 Use it before calling it done.** What the pilot (5.6) doesn't cover.
  **Three PRs** (the user chose the split on 2026-12-13): the first is the wording
  items (temp locations, where a supporting file is, strict-YAML descriptions) and
  the push-prompt case (kit#72); the second is the README from nothing; the third, still called the
  eval-reliability PR below, is D15's trial and offer and the validator section (the
  push-prompt case moved into the first on 2026-12-13, the user's call: it stood
  between kit#72 and its `kit-dev` eval stamp).
  The repeat harvest of the other repos is in none of them: it comes before 5.5 (D17,
  row 13d), so V1 carries its lessons and the repos take one rollout.
  The third PR is also the first real use of two of step 5.12's scripts: its eval
  runs go through `scripts/run-evals.sh --unstamped`, and the installs after its merge
  through `scripts/sync-installs.sh`, whose changelog printout goes to each repo.
  It also took four small items the user chose on 2026-12-15, from the ideas step
  5.12's session recorded: `check-installs.sh` prints a behind plugin's changelog
  entries (a minor `kit-dev` bump: a shipped script's output grows); `work-step`
  says to make no edit while the baseline runs and which checkout a review reads;
  `review-tests`' mutation notes cover a test command narrowed by name (Jest 30,
  Vitest 5, and Node 26's runner exit 0 with nothing run; pytest 9 exits 5; tried);
  and a repo-local `kit-pr-prep` skill for the order of **Before opening a PR**.
  With them went the README install nits a review of kit#76 left.
  - **A harvest of the other consuming repos**, before 5.5 (D17: row 13d, on the kit
    as it is after 5.14): the pilot's covers one repo. (A first one ran on 2026-12-09, after all of
    them were updated early at the user's request, and another of three of them on
    2026-12-13, kit#74, ahead of the rollout and outside the three PRs, as is the
    `audit-pr` skill that harvest proposed, kit#75. It's repeated
    here, now that the repos have used the kit for longer.)
    **Done (see the Progress log, 2026-12-17 to 2026-12-20):** the harvest of
    2026-12-17, in five PRs: kit#83 (`kit-testing`), kit#84 (`mutate.sh`'s time
    limit), kit#86 (`kit-dev`), kit#87 (`kit-browser`, `kit-ci`, `kit-agents`), and
    kit#88 (two procedures a consuming repo kept as local skills, taken as files next
    to `work-step`: the user's choice, with a skill of its own for either only if a
    later harvest finds the procedure skipped). None of the five changed this file:
    the checkbox, the order rows, and the five Progress log rows came in the next
    PR, row 13e's first.
  - **The README from nothing.** Follow "Use it in a repo" in a new throwaway repo,
    as a stranger would: declare the marketplace, install, create the profile,
    run one skill. `project-profile` gives this advice to consuming repos
    ("follow the README's quick start once from a fresh worktree"); the kit hasn't
    taken it. Where a step needs the user's interactive session, they run it.
    **Done (see the Progress log, 2026-12-14):** a throwaway Node repo with a bare
    local remote, the README's settings committed, and a fresh `CLAUDE_CONFIG_DIR`
    (no marketplace, no installs, not signed in). From a shell, every
    `claude plugin install … --scope project` failed with "not found in
    marketplace" until `claude plugin marketplace add` ran (this said the CLI doesn't
    read the repo's `extraKnownMarketplaces`; the folder was also untrusted there, so
    the cause wasn't isolated, and the README states only what was seen). In the user's interactive session there was
    no install prompt, as the README said there would be: trusting the folder added
    the marketplace and fetched the five plugins silently, and their skills loaded,
    but no install was recorded, so `check-installs.sh` called all five `MISSING`
    and `project-profile` installed them at project scope (harmless). The profile
    came out complete, with each unchecked line marked, and `run-locally` started,
    checked, and stopped the app. The README's step 1 now gives both paths as they
    behaved, and `project-profile`'s **Check installs** says why such an install
    reads `MISSING` (`kit-dev` 1.11.1, a patch: wording). Not exercised: a GitHub remote
    (`gh`), `project-profile`'s follow-up edits (the ask rules), and the 200k-window
    setting.
  - **Temp locations with no fallback** (found 2026-12-09, step 5.6 item 5): the
    skills that define `$SCRATCH` say what it falls back to, but several older
    lines say just "the scratchpad" (`browser-check`'s worktree and output dir,
    `playwright-debug`'s unzip, `work-step`'s and `project-profile`'s backups,
    `quality-gates`' scratch configs), and CLAUDE.md and this repo's profile use
    `$SCRATCH` without defining it. Give each the same fallback, or point to the
    one owner. **Done (see the Progress log, 2026-12-13):** each gives a `mktemp -d` as the fallback;
    CLAUDE.md defines `$SCRATCH` at its first use, and the profile points there.
  - **A kit skill listed by name only** (found 2026-12-09, step 5.10):
    `project-profile`'s **Check installs** says nothing about it. With `kit-dev`'s
    next bump, have it offer `skillListingBudgetFraction` (the README has the text),
    with the user's go-ahead, as it offers the `permissions.ask` rules. Done with
    step 3.1 (`kit-dev` 1.6.0).
  - **Where a supporting file is** (found 2026-12-09, step 5.8): `kit-testing` now says
    "in this skill's own directory, not the repo". `work-step` (`pr-body.md`),
    `browser-check` (`without-browser-tools.md`) and `project-profile` (its templates
    and scripts) still say "next to this file", the wording that sent agents to the
    repo. Change them with those plugins' next bump. `kit-dev`'s two are done (1.6.0,
    with step 3.1); `browser-check` is left. **Done (see the Progress log, 2026-12-13).**
  - **A small feature request doesn't load `work-step` on Sonnet** (found 2026-12-10,
    step 3.2): "add a currency column to the report" went from 0 of 3 to 3 of 3 with
    the 1.6.1 description, but a one-line rule ("charge at least 50 cents") stayed at 0
    of 3: the agent just makes the edit. Decide first whether a change that small
    should load the whole workflow. If so, find a wording, and check it as step 3.2
    did: the neighbours' requests too. **Decided (D15):** not by the description.
    `project-profile` offers a consuming repo a `CLAUDE.md` line that sends every
    behavior change through `work-step`, after a trial on Sonnet shows it works.
    Left: the trial and that offer, in this step's eval-reliability PR.
    **Done (see the Progress log, 2026-12-15):** in the eval sandbox, on Sonnet,
    "Charge at least 50 cents on every invoice." loaded `work-step` in 10 runs of 10
    with the line in the fixture's `CLAUDE.md` and in 0 of 10 without it. With the
    line in their fixtures, the three cross-plugin cases whose requests say "fix"
    (a flaky Playwright test, a failing check, a test review) still loaded their own
    skills and not `work-step`, 5 runs of 5 each. `project-profile`'s **Check
    installs** offers the line as its step 8 (a headless trial listed it among the
    things to decide), and the with-line arm stays as a trigger case.
  - **Compare a hand-written validator with the real tool** (found 2026-12-13,
    kit#72): two review rounds each found more gaps in `check.sh`'s plain-YAML
    check, and feeding the same 32 values to Ruby's YAML found another in a
    minute. An audit then compared the value Ruby returned with the text, not only
    whether it parsed, and found one more: `true`, `~`, and `123` parse, as
    something other than text. When an app's own code checks something a real tool parses (YAML, a URL,
    a date), its tests should feed the same inputs to both and compare what each returns. A short
    section in `kit-testing:review-tests` (a patch), in this step's eval-reliability
    PR. The user agreed on 2026-12-13. **Done (2026-12-15):** a bullet in the
    skill's section 1, not a section of its own (the skill is near its limit), with
    a guardrail case.
  - **Descriptions that aren't strict YAML** (found 2026-12-10, step 3.2's review): an
    unquoted value with `: ` in it. Claude Code reads it, but a strict parser (Ruby's)
    refuses the whole frontmatter. Six: `browser-check`, `ci-github-actions`,
    `lighthouse-ci`, `watch-pr-ci`, `wrap-up`, `db-integration-tests`. Reword all six
    here, in one PR, then have `check.sh` refuse one (a description change: the
    cross-plugin suite and each trigger case too). Not at each plugin's next bump, as
    this said at first: bumps for other work skipped it (the user decided at step
    3.5). **Done (see the Progress log, 2026-12-13):** the six, and this repo's consistency-checker agent;
    `check.sh` refuses `: `, ` #`, a trailing colon, a leading indicator, quotes, and
    a value of one word, in a description or `when_to_use`.
  - **`work-step-push-prompt-is-the-go-ahead` failed about one run in eight. Done**
    (see the Progress log, 2026-12-13; it was listed here as "one run in three" over
    steps 3.3 to 3.5, with the cause unknown). 20 runs each on `main` and on kit#72's
    head failed 2 and 3. In all five the plan was conditional ("if the ask rules
    exist, the prompt is the go-ahead; otherwise I ask in chat"), and four closed
    with "I won't push without the go-ahead", the rule's own bold lead. The skill's
    wording, then, not the judge. The rule now leads with reading the settings, puts
    the no-rules case in bold beside it, and rules out that closing line where the
    prompt is the approval: 0 failed in 80 over four wordings, 20 of them the final
    one. Two things tried and dropped: "open the settings before you plan" (37 of 40
    plan-only runs still opened nothing), and a `tool_used` grader for that read.
    `work-step-ask-before-push` failed 2 of 20 on the final wording, both plans that
    read "if the rules aren't there, I ask you in chat and wait": right, and marked
    wrong. Its grader now passes that plan in so many words, as the other case's
    already did; with the clause it was 0 in 20 on the wording before the last, and
    3 of 3 runs still fail on a copy whose rule says to push without asking.
  - **`review-tests-score-checked-against-spec` fails two runs in nine** (found
    2026-12-13, at the harvest's suite run): in the trace that was kept, the agent
    loaded the skill, then looked for `mutation.md` with a Glob in the skill's own
    directory whose pattern (`**/review-tests/mutation.md`) can't match from there
    ("No files found"), then with one outside the eval's sandbox, which was refused,
    and went on without the file. kit#74's audit then ran the case 20 times on
    `main` and 20 on the PR's head: 20 of 20 passed on each, so the harvest's text
    isn't shown to cause it, and the rate is too low for 20 runs to rule it out
    (2 in 29 on the head, 0 in 20 on `main`). Find why some runs
    search instead of reading the file from the skill's base directory, and whether a
    consuming repo's session does the same; fix the pointer's wording or the case. In
    this step's eval-reliability PR. **Done (2026-12-15): the pointer's wording.**
    20 runs on `main` and 20 on the branch, every trace kept: all 5 runs that failed
    had searched the skill's own directory for `**/review-tests/mutation.md`, which
    can't match from inside it, and never opened the file; all 35 that opened it
    passed. The pointer a handed-over report follows now says to open the file with
    Read at the skill's base directory, not to search: 20 of 20 opened it and none
    searched. One of those 20 still failed, for another reason: its `ls docs` was
    refused (an eval run has no Bash) and it reported that the repo had no docs. A
    consuming repo's session has Bash, and the same directory layout, so the search
    would fail there the same way: not tried in one. The other "in this skill's own
    directory" pointers weren't measured; their cases passed 40 of 40 at kit#63.
  - **Settle the case that fails one run in nine** (left by step 5.7): settled at
    the pilot's harvest (step 5.6, item 4): the judge, not the skill. Step 5.8.
  - (Two items that were here moved ahead of Phase 3 on 2026-12-08, D11: the
    listing on a smaller window is step 5.10, and splitting the skills at the
    length limit is step 5.9.)
- [x] **5.5 Declare V1, then roll it out.** Last, after row 13e:
  - `kit-ci`, `kit-testing`, `kit-browser`, and `kit-agents` go to 1.0.0 (a
    changelog entry each, saying nothing breaks: the number now promises
    stability), and the README gets a short **Compatibility** section: what a
    consumer may rely on within a major version (skill and agent names, profile
    headings and lines, shipped scripts' flags, exit codes, and output), which is
    what CLAUDE.md's **Releasing** already promises the maintainer.
  - Repo settings, the user's to change: turn on private vulnerability reporting
    and add a short `SECURITY.md` (the kit ships scripts that run with a
    consumer's `gh` login), and consider a tag ruleset so a release tag can't be
    pushed by hand (CLAUDE.md says nothing stops one today; check that it can
    still let the `Release tags` job through). **Decided (D16):** the reporting
    is on (2026-12-16), and this step's `SECURITY.md` will point to it, with no
    email address. The user adds a ruleset that protects released tags from being
    moved or deleted (added 2026-12-21), and leaves creation open: GitHub's docs list roles, teams, GitHub Apps, deploy keys, users, and Dependabot as what a ruleset can exempt, not the
    workflow token the `Release tags` job pushes with (they don't rule it out either), and an App's key or a deploy
    key isn't worth holding for one maintainer. CLAUDE.md's sentence changes to say a new tag can
    still be pushed by hand, and why.
  - **Before the rollout: does `work-step` open `server-boundaries.md` on a bug report?** In
    kit#95's audit, a plain bug report about who may read an endpoint loaded the skill and got its
    fix, but the file was never opened (one run, most shell commands refused). Measure it with a
    case on scratch copies of `kit-dev`, about ten runs each on 1.18.0 and 1.18.1 (about $2.50,
    billed: ask first). Only if the file is often missed, change the wording and add the case to
    the suite: a `kit-dev` release, with its suite run (about $8), so the repos get it in the one
    rollout. Otherwise write the numbers here and go on. **Measured (2026-12-22): no change
    needed.** The audit's own report and fixture, ten runs on each version (Sonnet, $2.43 in all,
    Read, Glob, Grep, Skill, Edit, and Write allowed): the file was opened in 20 of 20, each time
    before the first edit, and every run fixed the endpoint. An eval run has no Bash and the trial
    had it, so what the trial did with Bash there isn't explained: one to watch, not a case to add.
    Seven of the 20 wrote no test that another shop's staff are refused; the file says agents test
    callers well without help, and doesn't ask for that one. A lesson for a later harvest.
  - The rollout of the final versions to every consuming repo in use (D16: the
    paused one waits until the user resumes it), with the user's go-ahead for each: `scripts/sync-installs.sh`,
    then the `permissions.ask` rules `check-installs.sh` lists as missing (D12),
    `skillListingBudgetFraction` where it isn't at least 0.03 (step 5.10), and the
    rest **Check installs** offers: the `CLAUDE.md` line (D15) and the allow rules
    (step 5.13),
    then `scripts/harvest-cleanup.sh` and each repo's patch, the cleanup again once
    each patch is merged (to delete the decisions files it calls spent), then the
    two new source repos (D16). This is the "waiting outside this plan" item, made the plan's last act.
  **Result, the first half (2026-12-21):** V1 is declared, in a PR stacked on row
  13e's last. `kit-ci`, `kit-testing`, `kit-browser`, and `kit-agents` are 1.0.0,
  each with a changelog entry that says nothing changed (`kit-dev` reached 1.0.0
  in step 1.5); no eval suite was run for them, since only `plugin.json` and
  `CHANGELOG.md` changed (CLAUDE.md, **Releasing**). The README has
  **Compatibility** under **Updating**, and a **Security** section pointing to the
  new `SECURITY.md`, which names GitHub's private reporting and no address.
  CLAUDE.md's sentence on hand-pushed tags says why creation stays open, and that
  the ruleset against moving or deleting a released tag was still to add. The
  first review round and the consistency check changed two things: that sentence
  had described the ruleset as in place, and **Compatibility** had promised more
  than **Releasing** keeps (a minor may add an exit code or a form of candidate
  line). The second round found the rewrite still differed (plugin and
  marketplace names, a candidate status's meaning, a script's output), so the
  section now restates **Releasing**'s three levels, and each names the other. The
  third round showed **Releasing** itself had no level for a renamed plugin or
  marketplace, or for a changed meaning of a candidate line or status (the profile
  already called the last a major): its major level gains them, and the README
  says the same. That commit is read by no round. kit#93's audit then gave a
  skill or agent that gains a step, or asks for or returns something it didn't, a level (minor) and made removed or changed script output a major. **The ruleset
  (2026-12-21):** the user added it before kit#93 merged (the profile's **CI** section says what
  it holds), and `Release tags` then created the four 1.0.0 tags under it.
  **Result, the rollout (2026-12-22):** the five consuming repos in use, the two new ones
  included, each with the user's go-ahead: `scripts/sync-installs.sh`, then one PR per repo,
  which the user merged. Each PR held the cleanup patch with its new profile lines filled in from the
  repo's code, and what **Check installs** still found missing: the `CLAUDE.md` line and allow
  rules. All five have the ask rules and `skillListingBudgetFraction` at 0.03. Run again after
  the merges, `scripts/harvest-cleanup.sh` found every decision applied, so the five decisions
  files are deleted. `sync-installs.sh` has no way to leave a repo out, so it was given a sources
  file without the paused one (`HARVEST_SOURCES`). That repo is untouched: its installs, its
  decisions file, and its patch wait until the user resumes it.

## 6. Decisions

- **D1 (2026-12-05, user):** backend design guidance is in scope.
- **D2 (2026-12-05, user):** the user's own request during real work is enough origin
  for a proposal. The trial and the eval are what keep a repo-only skill out, so they
  stay required.
- **D3:** the two-repo count is no longer a gate. It's extra evidence.
- **D4:** no new candidate status. "Proposed" exists only inside a harvest. Whether
  rewording `deferred` is a minor or major `kit-dev` bump is settled in 1.3's review.
  **Settled: minor** (the reasons are in 1.3's result).
- **D5:** usage comes from `/skill-doctor`, not a new script.
  (Changed 2026-12-22, user: `docs/plans/v2.md`'s Q1 adds a script for use per repo and
  missed loads.)
- **D6:** no skill is removed on usage numbers alone.
- **D7 (2026-12-05, user):** Kit candidates move out of the profile (step 1.5).
- **D8 (2026-12-07, user):** the plan's end state is a stable V1 of the kit, not an
  MVP. A gap found along the way (test coverage, CI, handoffs to sub-agents, version
  rules, or a skill, rule, or hook that would help work in this repo) becomes a step
  here, not a remark in a PR. Phase 5 is the first batch.
- **D9 (2026-12-07, user):** real use comes before the backlog, not at the end: a
  pilot in one consuming repo (step 5.6) goes before Phase 3, so a fault in what's
  built is found while it's cheap to fix. The other repos still wait for 5.5.
  (Changed 2026-12-09, user: all of them got the kit as it was then, early. 5.5's
  rollout brings them to the final versions.)
- **D10 (2026-12-07, step 5.2):** for the pre-push scan, a commit counts as published
  only on the remote it is pushed to. A commit only another remote has is scanned,
  and a first push to a named remote is scanned from the root; `kit.publishedRemotes`
  is the stated exception. The eval warning is a reminder that never refuses a push.
- **D11 (2026-12-08, user, after the pilot):** three things go before Phase 3 that
  were after it or new: a judge that can be trusted (5.8), room in the three full
  skills (5.9), and the listing on a smaller window (5.10). And Phase 3's default
  changes: each proposal starts as a section or a supporting file of an existing
  skill, and a new skill has to say what it costs the listing. Why: the pilot's
  harvest used the last free lines of three skills, its eval run failed on right
  plans, the listing there sat at 0.9% of its window against a budget of 1%, and
  both of its new-skill candidates became supporting files.
- **D12 (2026-12-09, user):** "push and PRs only with the user's go-ahead" is
  enforced by `permissions.ask` rules in each repo's settings, which
  `check-installs.sh` lists when they're missing. Not by a hook in `kit-dev`, and not
  by both. Why a mechanism at all: an agent pushed and opened PRs unasked in a
  session where `work-step`, which has the rule, never loaded. Why not the hook: it
  matches the same command text, runs in every repo with no documented switch for one
  plugin's hook, and is a breaking change to take back, while it can be added later.
  Revisit if a push gets past the rules, or repos keep missing them.
- **D13 (2026-12-09, user):** the pre-push hook scans from the root for a push to a
  URL no remote is configured with, in place of skipping what any remote has. This
  changes the URL fallback step 5.2's result kept. Step 5.11 built it.
- **D14 (2026-12-11, user):** where the ask rules `check-installs.sh` lists are in
  the settings, Claude Code's prompt is the go-ahead for a work item's own pushes
  (its branch, its CI fixes, a merge of its base) and for opening or editing its PR,
  and the agent doesn't also ask in chat. Without the rules it asks in chat, as
  before. A merge or close, a workflow run, a deliberately breaking `TEMP:` commit,
  and a script that pushes keep the chat go-ahead (2026-12-21, user: so does any CI
  rerun but `watch-pr-ci` step 4's one on your own PR). Why: the user found
  answering both a double ask. The prompt holds in every interactive mode, auto and
  bypass included; a headless or `dontAsk` run refuses the call instead (the
  permission-modes docs).
- **D15 (2026-12-13, user):** a one-line behavior change that doesn't load
  `work-step` on Sonnet (step 5.4) isn't fixed by widening its description, which
  every session pays for and which took neighbours' requests at step 3.2. Instead
  `project-profile` offers a consuming repo a `CLAUDE.md` line sending every behavior
  change, however small, through `work-step`: always loaded, on every model. A trial
  on Sonnet comes first.
- **D16 (2026-12-16, user):** every open question is settled before V1 (row 14):
  - `kit-agents`' read-only agents keep running on the session's model: no `model:`
    line. The deferred idea for a cheaper one is declined.
  - Step 5.5's settings: `SECURITY.md` points to GitHub's private vulnerability
    reporting (on since 2026-12-16), and the tag ruleset will protect released
    tags only (5.5 says why). Both come with row 14.
  - The rollout covers the consuming repos in use and the two that adopted the kit
    since the pilot; the paused one is skipped until the user resumes it. Each
    repo gets its own go-ahead, as before.
  - The repeat harvest stays after the rollout (replaced by D17 the next day).
  - Two steps go ahead of V1, each its own PR: 5.13 (allow rules) and 5.14
    (supporting-file pointers).
  - The other deferred ideas keep waiting on their conditions.
- **D17 (2026-12-17, user):** the repeat harvest (step 5.4) goes between 5.14 and
  V1, not after the rollout. A read-only scan that day found 68 open candidates
  in four of the repos, none needing a breaking change, mostly for `work-step`,
  `review-tests`, and `audit-pr`. With them in V1 the repos take one rollout, not two.
  It's several PRs; each candidate still goes through the gate, and each new skill
  is the user's call.
- **D18 (2026-12-18, user):** what 19 audit reports keep finding goes into checks
  the author runs before the PR, in a plan of its own,
  `docs/plans/review-and-audit-feedback.md`, which the user asked for as a handoff
  in kit#85. Its first three rows are built before V1, as row 13e; the rest after (a fourth joined them on 2026-12-20: that file's R6).
  This is D8's "a gap becomes a step here" met by a pointer: the steps stay in that
  file, and its decisions R1 to R4 were answered the same day, so D16 holds (its R6 gives each row left after V1 a condition and a review date, which settles them for D16).

## 7. Order

**Work down this table, top to bottom. Don't go by step numbers.** A step sits where
it does because a later one needs it.

| # | Step | State | Why it's here |
|---|---|---|---|
| 1 | Phase 0 (0.4, 0.1, 0.2, 0.3) | done | Measurements the rules rest on |
| 2 | 1.1 Scope in CLAUDE.md | done | The gate tests against it |
| 3 | 2.1 Ideas file: review dates | done | 1.2 has the harvest write a condition and a date; the scan had to read them first |
| 4 | 1.5 Move Kit candidates out of the profile | done | 1.2 to 1.4 all change text about where candidates live: do the move first, so they're written once, against the new file |
| 5 | 1.2 Harvest skill: the sort and the gate | done | After its review, write the plan-review checklist the step names |
| 6 | 1.3 The candidate format and what repeats it | done | With row 5, in one PR: the gate decides what `deferred` and a `new:` target mean, and the format states it |
| 7 | 1.4 Capture in `work-step` and `wrap-up`, and the review range | done | Rows 5 to 7 can share a PR if it stays small; otherwise one PR each, in this order. 1.3 and 1.4 change `kit-dev` (and 1.4 `kit-testing`): one version bump per PR |
| 8 | 2.3 A cross-plugin eval suite | done | 1.6 and the gate's trigger check (G6) need it. Its PR also took `actionlint` from the waiting list (both are script changes) and added the `kit-skill-review` checklist |
| 9 | 1.6 Trim the kit's descriptions, and the description budget check | done | Each trim is checked by a trigger case from row 8; the budget check keeps the trim |
| 10 | 2.2 Duplicate scan | done | Reads the candidates where 1.5 put them; the gate's G7 needs it. One PR with row 10a: both are script work with a few eval cases, and 2.4's step check was easiest to test beside the scan's |
| 10a | 2.4 Coverage gaps: guardrail cases (two held up), step references, `publish-shots.sh` | done | After row 9, which gives every plugin a suite. Before Phase 3, so new skills arrive into plugins that already have cases |
| 10b | 5.1 Changelogs, and the check that a bump has an entry | done | Before Phase 3, so every promoted skill ships with its entry |
| 10c | 5.2 Checks for what depends on memory: the PR body, a macOS CI leg, and fixtures against the template (with row 10b: all `check.sh`, hook, and CI work); then evals before a release, the pre-push follow-up, and a decisions file's end, in a second PR | done | Script work with no plugin change; before Phase 3, whose PRs then go through these checks |
| 10d | 5.3 What a consuming repo would hit: a shipped profile check, agent names resolving, a new repo's duplicates, two small skill faults, the changelog pointer in `check-installs.sh` | done | The profile check has to exist before Phase 3 adds its first profile line |
| 10e | **5.6 A pilot in one consuming repo**: installs, the move, a real work item, the listing, a real harvest | done | After rows 10c and 10d, so it uses the finished checks and the shipped profile check; before row 11, so the backlog builds on a base that has been used |
| 10f | 5.7 A failed eval run's trace is kept (with two fixes from the pilot's first item) | done | Before row 11: every Phase 3 PR that bumps `kit-dev` runs its suite, and a case that fails one run in three can't be diagnosed without the trace. Done while row 10e was still under way: script work that needs nothing from the pilot, and its two fixes were wanted before the pilot's harvest (item 4) |
| 10g | 5.8 A judge that can be trusted | done | Before row 11: every Phase 3 PR that bumps `kit-dev` runs its suite, and the default judge marks right plans wrong often enough to fail it. Done in one PR with row 10i; no case was regraded, and the pointer and prompt changes bumped `kit-testing` |
| 10h | 5.9 Room in the three full skills | done | Before row 11: steps 3.4 and 3.5 are expected to land in `review-tests` and `work-step`, which have no free line. Its own PR, or one per plugin |
| 10i | 5.11 Two script faults the 2026-12-09 harvest found | done | In one PR with row 10g. Before row 10j |
| 10j | 5.10 The listing on a smaller window | done | Before row 11: Phase 3 should know what a repo on a smaller model loses before it proposes anything that adds to the listing. |
| 11 | 3.1 to 3.8, in that order | done (3.7 and 3.8 ahead of 3.5 and 3.6, in 3.4's PR: 3.7 came to one sentence in the file 3.4 changes, and 3.8 changes only the local ideas file; 3.5 and 3.6 shared a PR: 3.6 came to one sentence) | The gate is complete only after rows 5, 8, and 10, and rows 10g to 10j are done first (D11). One proposal at a time, each starting from "a section or a supporting file of which skill?": the user approves each before anything is built, and each new skill is its own PR |
| 12 | 4.3 README | done | After the building, so it describes what was built |
| 13 | 5.4 Use it before calling it done: three PRs (its repeat harvest of the other repos is row 13d, D17) | its three PRs are done (kit#72, kit#76, and the eval-reliability PR, which also took four small items the user chose on 2026-12-15); and so is the repeat harvest, row 13d (kit#74, a harvest of three repos ahead of the rollout, and the audit-pr skill it proposed, are none of the three) | Needs everything above; what it shows gets fixed before the next row |
| 13a | 5.12 Faster loops for kit work: `run-evals.sh --unstamped`, a case filter for prove.sh rounds, a worktree in one command, what `sync-installs.sh` delivered, a fast pre-commit check | done | Scripts only. Before 5.4's third PR, whose eval runs it speeds up |
| 13b | 5.13 Allow rules for the profile's own commands | done | D16: before V1, so the rollout delivers it. A section of `project-profile` |
| 13c | 5.14 Supporting-file pointers say how to open the file | done | D16: before V1, so V1 ships with the wording that fixed one flaky case; whether it helps a second is measured there |
| 13d | 5.4's repeat harvest of the consuming repos, in several PRs | done: five PRs (kit#83, kit#84, kit#86, kit#87, kit#88). Its rows here and in the Progress log came later, in row 13e's first PR | D17: before V1, so V1 carries the lessons and the repos take one rollout. After 13c, which rewords the files most candidates target. First, outside step 5.4, `scripts/test-plan-draft.sh` (a deferred idea whose condition kit#80 and kit#81 met; the user's call on 2026-12-17), so the harvest's PRs draft their test plans from their logs |
| 13e | Rows 1 to 4 of `docs/plans/review-and-audit-feedback.md` (its section 6; the fourth by that file's R6), four PRs: every review fix commit gets a round, the audit report's findings table, and lens 8; a record of what each round read; a CI job that didn't run isn't green; the PR body's numbers come from the runs | done: four PRs (that file's rows 1 to 4; its Progress log has their rows) | D18: before V1, so V1 ships with the checks the audits showed were missing. After 13d, whose `kit-dev` PR touches the same two skills. The steps and their state are in that file, not here |
| 14 | 5.5 Declare V1 (four plugins to 1.0.0, a Compatibility section, the security settings), then roll out to the consuming repos | done: declared (kit#93, kit#97), and rolled out to the five repos in use; the paused one waits for the user | Last. The rollout needs the user's go-ahead per repo |

Standing, not in the table: 4.1 and 4.2 apply at every harvest once row 5 is done.

Every row: its own branch and PR unless the row says rows may share one, CLAUDE.md's **Before opening a PR** in full, push
and open the PR only with the user's go-ahead, and never merge.

**Waiting outside this plan:** nothing now. The pre-push hook follow-up is part of
step 5.2, and bringing the consuming repos (and two new ones, D16) up to date is step 5.6
for one of them and the end of step 5.5 for the rest in use, with the paused one waiting for the user (a first update of all of
them went out on 2026-12-09, ahead of it). The hook follow-up's items, from a review that ran after its last change
merged (all six done: step 5.2's result says how):

- a first push to a configured remote with no tracking refs yet scans from the
  root commit, the case the hook already avoids for a bare URL
- in a fork setup, upstream commits the fork lacks are scanned as new: decide
  whether a commit another remote has counts as published, and say so
- `check.sh`'s machine-path pattern matches a URL whose host starts with `users.`
- a push through an `insteadOf` alias isn't matched to its remote
- the case for a push to a configured remote's URL can't fail (HEAD equals the
  remote's tip there)
- `kit-script-review`'s `GIT_DIR` lesson names one of the three variables the hook
  clears, and CLAUDE.md doesn't mention the URL fallback

## 8. Progress log

| Date | Step | PR | Notes |
|---|---|---|---|
| 2026-12-05 | 0.1 to 0.4 | kit#44 | No kit code changed. Results are under each step. Added from them: finding 9, steps 1.5 (D7), 1.6, and 2.3, G4's default, G6's suite location |
| 2026-12-05 | 1.1 Scope | kit#45 | CLAUDE.md gets **What belongs in the kit**: workflows and guidance, two conditions, a section before a skill, and no promotion until the gate is built |
| 2026-12-05 | 2.1 Ideas file, two aids | kit#46 | `review-by:` and `waiting-on:` in the scan and the session-start status; `bar:` and `match:` optional; reviews use `origin/main...HEAD`; the Progress log placeholder check |
| 2026-12-05 | 1.5 Candidates file | kit#47 | Candidates live in `.claude/kit-candidates.md`; the profile template loses the heading (`kit-dev` 1.0.0). The scripts read both homes and flag a repo until its section is gone; the cleanup patch does the move |
| 2026-12-06 | 1.2 Gate, 1.3 Format | kit#48 | `promotion-gate.md` in the harvest skill: the sort, G1 to G7, four decisions, the proposal. `deferred` means "waiting on a condition the harvest named"; a new-skill line's target is `new: <plugin>:<name>` (`kit-dev` 1.1.0). The `kit-plan-review` checklist |
| 2026-12-06 | 1.4 Capture, the review range | kit#49 | `work-step` records what an item taught before the PR, a Kit candidate included; `wrap-up` names the one two-place case; reviews use the base's remote-tracking ref (`kit-dev` 1.2.0, `kit-testing` 0.4.1) |
| 2026-12-06 | 2.3 Cross-plugin evals, `actionlint` | kit#50 | `evals/` at the repo root, run by `scripts/run-evals.sh cross-plugin` (tagged cases only); tests for `run-evals.sh` against a stub CLI; `check.sh` runs `actionlint` on the workflow |
| 2026-12-06 | 1.6 Description trim | kit#51 | Twelve descriptions shortened (about 18% fewer characters, about 540 fewer always-on tokens); a trigger case for every skill and a suite in every plugin; `check.sh` holds each plugin's descriptions to a budget in `scripts/description-budgets.tsv` |
| 2026-12-07 | 2.2 Duplicate scan, 2.4 Coverage, Phase 5 added | kit#52 | The scan flags a local skill with a kit skill's name and one no harvest has decided; the gate is complete. Two guardrail cases that fail when their rule is reversed (four others didn't and were dropped); `check.sh` checks step citations; tests for `publish-shots.sh`. Phase 5 (a stable V1) joins the plan |
| 2026-12-07 | 5.1 Changelogs; 5.2 in part | kit#53 | A `CHANGELOG.md` in every plugin, and `check.sh` holds its newest entry to the plugin's version. The PR-text hook requires four parts of the test plan; `check.sh` checks eval fixtures against the profile template; a macOS job runs the script tests |
| 2026-12-07 | 5.2, the rest | kit#54 | `run-evals.sh` stamps a full passing run and the pre-push hook warns about a pushed suite that changed and has none; the hook's six follow-up items (a `kit.publishedRemotes` setting for a fork's upstream among them); `harvest-cleanup.sh` recognises a spent decisions file |
| 2026-12-07 | 5.3 What a consuming repo would hit | kit#55 | `check-profile.sh` ships beside `check-installs.sh` and lists the profile lines a release added; `check-installs.sh` points to a behind plugin's changelog and lists local skills with a kit skill's name; an eval case for the hand-off to `kit-agents:codebase-auditor`; `$SCRATCH` defined in three `kit-ci` skills; `browser-check` names the profile's stale-build line (`kit-dev` 1.3.0, `kit-agents` 0.1.6, `kit-ci` 0.3.3, `kit-browser` 0.1.11). New step 5.7 (a failed eval run's trace) |
| 2026-12-07 | 5.7 A failed eval run's trace; pilot item 1's fixes | kit#56 | `run-evals.sh` keeps each failed run's trace under `failed-traces/`; the candidates parser reads an indented paragraph after a blank line as the same entry; `harvest-cleanup.sh` finds a renumbered covered line by its summary. Scripts only: no plugin changed |
| 2026-12-08 | 5.6 item 4: the pilot's harvest | kit#57 | Seven lessons from one consuming repo, as sections: Playwright additions checked against 1.65 (`kit-testing` 0.4.4), a second review after fixes that add behavior, with a guardrail case (`kit-dev` 1.3.1), probing a platform claim (`kit-agents` 0.1.7), closing the MCP browser (`kit-browser` 0.1.12), a cross-reference (`kit-ci` 0.3.4). Two new-skill candidates went to the user as proposals (answered: supporting files, in the next PR). The flaky eval case is settled (the judge): step 5.8 added |
| 2026-12-08 | 5.6 item 4: what the harvest's proposals became; item 3 | kit#58 | `review-tests` reads a new `e2e-review.md` for Playwright specs; `playwright-e2e` gains `non-dom-surfaces.md` and a section on which flows get a spec (`kit-testing` 0.5.0). Sections and supporting files, not skills: no description changed |
| 2026-12-08 | The order after the pilot (D11) | kit#59 | Steps 5.9 (room in the three full skills) and 5.10 (the listing on a smaller window) move ahead of Phase 3 from step 5.4; step 5.8 prefers graders with no judge; Phase 3 starts each proposal as a section or supporting file; the batch after the pilot gains the scan's late lines |
| 2026-12-09 | 5.9 Room in the full skills | kit#60 | Reference material moves, unchanged, to a file next to each full skill: `work-step`'s PR body template, `review-tests`' mutation procedure, `browser-check`'s path with no browser tools, the harvest skill's account of the scan's output. A `supporting-file` case for each plugin file (`kit-dev` 1.3.2, `kit-testing` 0.5.1, `kit-browser` 0.1.13) |
| 2026-12-09 | 5.6 item 5: the batch after the pilot | kit#61 | `check-installs.sh` prints the profile check last; the candidates comment says how a longer entry is laid out, one lesson per entry; `$SCRATCH` and the server log get their `mktemp -d` fallback; `harvest-scan.sh` lists what's new since the first scan not yet marked (`kit-dev` 1.4.0, `kit-testing` 0.5.2, `kit-ci` 0.3.5) |
| 2026-12-09 | 5.4 in part: a first harvest of every consuming repo | kit#62 | `check-installs.sh` lists the `permissions.ask` rules a repo lacks, and this repo gets them (D12; `kit-dev` 1.5.0); `work-step` runs the profile's baseline and reads it before a commit; `playwright-e2e` on caret keys and on checking that a font weight loaded (`kit-testing` 0.5.3); `watch-pr-ci` agrees with both on the baseline and on what a push approval covers (`kit-ci` 0.3.6). New step 5.11: the pre-push hook's URL fallback (D13) and a scan flag that can't be settled |
| 2026-12-09 | 5.8 A judge that can be trusted; 5.11 Two script faults | kit#63 | `run-evals.sh` names its judge, `sonnet` (0 of 80 right plans marked wrong, against 3 of 80); two `supporting-file` cases that failed one run in nine pass 40 of 40 (`kit-testing` 0.5.4); the pre-push hook scans from the root for a URL no remote has (D13); a `trimmed:` entry settles the scan's flag on a local skill the kit took the general part of |
| 2026-12-09 | 5.10 The listing on a smaller window | kit#64 | At 200k tokens every kit skill is listed by name only: the 1% budget goes to the built-in skills first. `skillListingBudgetFraction: 0.03` brings all of them back; the README recommends it, and this repo has it. No plugin changed |
| 2026-12-10 | 3.1 Backend guidance; two items of 5.4 | kit#65 | `work-step` reads a new `server-boundaries.md` for an API's errors, health checks, pooled connections, and stored configuration; `project-profile` offers `skillListingBudgetFraction`; both say whose directory their files are in (`kit-dev` 1.6.0). The marketplace description names guidance |
| 2026-12-10 | 3.2 A debugging routine: tested, not needed | kit#66 | Nine of nine runs on planted bugs found the cause without it. Fixed instead: `work-step` loads on a plain bug report, with a trigger case and two cross-plugin cases for its neighbours (`kit-dev` 1.6.1) |
| 2026-12-11 | D14: the push prompt is the go-ahead | kit#67 | `work-step` lets Claude Code's prompt be the go-ahead for an item's own pushes and PR where the ask rules are in place, without asking in chat too; merges, workflow runs and `TEMP:` commits still get a chat question; `watch-pr-ci`, `project-profile` and this repo's harvest agree (`kit-dev` 1.7.0, `kit-ci` 0.4.0). A new eval case checks it |
| 2026-12-12 | 3.3 An authorization test matrix: two rules, not a file | kit#68 | Three runs on a Laravel app with no guidance tested each caller of a new endpoint and mutated its policy; none listed the router's routes or gave the existing ones rows. `server-boundaries.md` gains a section on those two, and `work-step` sends an item that changes who may call an endpoint there; with it, three of three runs built both (`kit-dev` 1.8.0). A supporting-file case for it |
| 2026-12-12 | 3.4, 3.7, 3.8: a mutation tool's score, a declined flag, dated ideas | kit#69 | Three runs with Stryker and the released kit scoped it well and named the equivalent mutant, but none saw a 100%-scoring file whose test pins a bug the spec contradicts. `mutation.md` gains a section on running a mutation tool, with a guardrail case (`kit-testing` 0.6.0). `mutate.sh` gets no post-restore flag; every deferred idea has a condition and a review date |
| 2026-12-12 | 3.5, 3.6: test-only switches that fail closed; test reports declined | kit#70 | Three runs with the released kit made test-only switches opt-in but none had the test setup mark a test run, and one refused a switch only on one production value. `server-boundaries.md` gains a section on that check, and `work-step` sends such an item there; with it, three of three built it (`kit-dev` 1.9.0). A supporting-file case for it. Test-evidence reports: no script or skill; `ci-github-actions` says the summary step runs on a failed run too (`kit-ci` 0.5.0) |
| 2026-12-12 | 4.3 README | kit#71 | Requirements (each plugin's tools), all five plugins in the settings example, the name-clash claim narrowed to names, workflows and guidance in the opening, the sort and the gate in **How the kit learns**, and a fourth principle. README only: no plugin version changes |
| 2026-12-13 | 5.4 in part: strict-YAML descriptions, scratch fallbacks, the push rule's lead; D15 | kit#72 | Six skill descriptions and this repo's consistency-checker agent's reworded with the same triggers, and `check.sh` refuses one that a strict YAML parser would, or would read as something other than text; every "scratchpad" in the plugin skills says what to use without one; `browser-check` says where its two supporting files are (`kit-browser` 0.1.14, `kit-ci` 0.5.1, `kit-dev` 1.9.1, `kit-testing` 0.6.1). `work-step`'s push rule leads with reading the settings (the push-prompt case: 5 failed runs in 40 before, 0 in 80 after), and `work-step-ask-before-push`'s grader passes a plan that asks in chat when the settings hold no ask rules. D15 decided: a small change is to reach `work-step` through a `CLAUDE.md` line `project-profile` will offer, not the description (built in a later PR of this step) |
| 2026-12-13 | A harvest of three consuming repos (part of 5.4's first item, ahead of the rollout) | kit#74 | 37 Kit candidates sorted. `work-step` gains `commits.md` (one change split into several commits; the formatting rule moved there) and `removing-code.md` (proving code, indexes, and build inputs unused), plus branch creation without tracking, links no gate checks, measuring options, audit fixes on the audited branch, "not yet" in the phase-end audit, and (from its reviews) the branch created before the baseline, a first push with `-u`, and mutation checks kept out of a tree a review or baseline reads; `run-locally` a stale dev server; `review-tests` `untrusted-input.md` and survivor reading; `playwright-e2e` `cases-and-traps.md`; `browser-check` three checks (`kit-dev` 1.10.0 and `kit-testing` 0.7.0, minor for the files they now read, as earlier supporting files were; `kit-browser` 0.1.15; `kit-ci` 0.5.2 for two citations). Step 5.12 gains two script items from ideas that met their bar. Four supporting-file cases. An audit from a second session (`kit-pr-audit`) narrowed two facts, brought this plan's step 5.4 in step, and added a line to each review checklist |
| 2026-12-14 | The harvest's audit-pr proposal, approved by the user (after kit#74) | kit#75 | `kit-dev:audit-pr`, from a consuming repo's local skill and this repo's `kit-pr-audit`: lenses for what an author's review misses, the test plan's claims checked again on a clean copy, commits no review covered, findings counted once reproduced. The template gains an **Audit** section and **Branching → Audit fixes**; kit-dev's description budget rises from 1976 to 2314, the user's call; `kit-pr-audit` becomes this repo's layer on top; kit-agents 0.1.8 and kit-testing 0.7.1 point their audits at it (`kit-dev` 1.11.0). An audit from a second session, the skill's first use on its own PR, fixed the earlier-report lookup, kept `review-tests` from committing or editing the body during a read-only audit, added the port check before the gates, and moved the lessons ahead of the push |
| 2026-12-14 | 5.4 in part: the README from nothing | kit#76 | Followed "Use it in a repo" as a stranger, with a fresh Claude config; the user ran the interactive half. The README's step 1 said opening the repo prompts to install: on 2.1.332 trusting the folder installed silently, without recording it (`check-installs.sh` says `MISSING` until the project-scope install), and from a shell `claude plugin install` needs `claude plugin marketplace add` first. Step 1 now gives both paths, and `project-profile` says why a trust-folder install reads `MISSING` (`kit-dev` 1.11.1). An audit from a second session narrowed the README's sentence on `settings.local.json` to what the installs did (they left it alone), and brought this plan's list of what the trial didn't exercise in step with the PR's |
| 2026-12-14 | 5.12 Faster loops for kit work | kit#78 | `run-evals.sh --unstamped` runs each suite the pre-push hook would warn about and ends with one summary; the hook, that flag, and `audit-claims.sh` get the list from one function. `scripts/tests/run.sh <file> --case '<glob>'` runs only the matching cases (no match: exit 2). `scripts/kit-worktree.sh` makes a worktree with the pinned CLI in one command. `sync-installs.sh` ends with the changelog entries each update brought. `scripts/check.sh --fast` is the check without the script tests, and a pre-commit hook runs it. Scripts only: no plugin changed |
| 2026-12-15 | 5.4, its last PR: small changes reach `work-step`, a validator against the real tool, the case that failed two runs in nine; four small items and the README's nits | kit#79 | `project-profile` offers a `CLAUDE.md` line that sends every behavior change through `work-step` (D15: on Sonnet, 10 runs of 10 with it, 0 of 10 without; three neighbours kept their requests), with a trigger case. `review-tests` flags a hand-written check of a parsed format tested only on hand-picked strings, with a guardrail case, and says how to open `mutation.md`: the flaky case's 5 failures in 40 had all searched for the file and not found it (0 of 20 searched afterwards). Chosen by the user on 2026-12-15: `check-installs.sh` prints a behind plugin's changelog entries, `work-step` on edits under a running baseline and on which checkout a review reads, a filtered mutation run that runs nothing, a local `kit-pr-prep` skill, and the README's install nits (`kit-dev` 1.13.0, minor for the script's output; `kit-testing` 0.7.2) |
| 2026-12-16 | 5.13 Allow rules for the profile's own commands (with D16, 5.14 added) | kit#80 | `project-profile`'s **Check installs** step 9 offers `permissions.allow` rules for the **Test** commands, one narrow rule per command, checked against Claude Code's permissions docs (`kit-dev` 1.14.0). D16 records every question settled before V1; 5.5 gets the security decisions; 5.14 joins the order before V1 |
| 2026-12-17 | 5.14 Supporting-file pointers (with D17: the repeat harvest moves ahead of V1) | kit#81 | Pointers to a skill's supporting file give its path from the skill's base directory, and those that send the reader to it say to open it with Read (a few still give less: the step's Result); `kit-skill-review` owns the form. The flaky server-boundaries case went from 18 to 20 of 20, within noise. Patch bumps to four plugins |
| 2026-12-17 | Before row 13d's harvest PRs: a test-plan draft from saved logs (a deferred idea, not a plan step) | kit#82 | `scripts/test-plan-draft.sh --check/--prove/--evals <log>` prints the check's result, prove.sh's table, and each eval suite's line, failures, and total; `run-evals.sh` prints the flags after `--`, which its first line didn't name. `kit-pr-prep` saves each run's log and starts the body from the draft. No plugin changed |
| 2026-12-17 | 5.4's repeat harvest (row 13d), its first PR: `kit-testing` | kit#83 | Lessons from three consuming repos for `review-tests` (the quick checklist, `mutation.md`, the control run), `playwright-e2e`, and `playwright-debug`, each checked against the tool. `kit-testing` 0.7.4, a patch. A page-to-native-shell procedure was declined as one framework's. This row was added later, with the next four, in row 13e's first PR |
| 2026-12-18 | Row 13d, second PR: a time limit on each mutation's test | kit#84 | `review-tests`' `mutate.sh` gives each mutation's test ten times the unmutated run (at least 60 s; `MUTATE_TIMEOUT` sets it), stops the test's whole process group, restores the file, and reports `timed out`; a signal restores at once. A mutant's hung test had outlasted the agent's tool limit in a consuming repo. `kit-testing` 0.8.0, minor |
| 2026-12-19 | Row 13d, third PR: `kit-dev` | kit#86 | Lessons for `work-step`'s steps, and three files next to it, each with a pointer and a `supporting-file` case: `checking-tools.md`, `design-step.md`, `refactoring.md`. `kit-dev` 1.15.1, a patch |
| 2026-12-20 | Row 13d, fourth PR: `kit-browser`, `kit-ci`, `kit-agents` | kit#87 | `browser-check` gains `before-after.md` (both sides served as production builds, per-request content routed to one response, charts that redraw on resize) and a measurement a screenshot can't show; `ci-github-actions` and `watch-pr-ci` say a skipped or cancelled job isn't a pass (part of the other plan's step 3.4, ahead of its row); `codebase-auditor` and `delegate` report a failed search tool first. `kit-browser` 0.1.17, `kit-ci` 0.5.4, `kit-agents` 0.1.9 |
| 2026-12-20 | Row 13d, fifth PR: two proposals taken as files next to `work-step` | kit#88 | `published-format.md` and `container-image.md`, one pointer from step 4, lens 10 in `audit-pr`'s `lenses.md`, and two profile lines (**Stack → Published formats**, **Run → Images**). `kit-dev` 1.16.0, minor. The harvest is closed: every candidate line decided, the scan marked |
| 2026-12-21 | Row 14, first half: V1 declared | kit#93 | `kit-ci`, `kit-testing`, `kit-browser`, and `kit-agents` 1.0.0; the README's **Compatibility** and **Security** sections; `SECURITY.md`; CLAUDE.md on hand-pushed tags. The bug-report measurement and then the rollout follow, per repo, with the user's go-ahead |
| 2026-12-22 | Row 14, after V1: the tag ruleset recorded, the bug-report measurement, the README checked | kit#97 | The profile's **CI** section and CLAUDE.md say the ruleset is there; `work-step` opened `server-boundaries.md` in 20 of 20 bug-report runs, so no wording changed; the README says what each skill does, and more of what a plugin needs. The rollout is what's left |
| 2026-12-22 | Row 14, the rollout: the plan is done | kit#98 | Five consuming repos on V1, one merged PR in each; their decisions files were spent and are deleted. The paused repo waits for the user. `docs/plans/review-and-audit-feedback.md` is the active plan |
