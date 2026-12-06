# Plan: a safer, less manual harvest loop

Status: **done**, apart from 1.5, which waits for its trigger (D8). Reassessed
2026-12-02 (decision D8). The consuming repos were left alone while it was built;
next they're brought current in one sitting, when the user starts it (D9): installs,
then a harvest, then the cleanup patches. Started 2026-11-30. Tick a step's checkbox and add its **Progress log** row in the PR that
completes it, with `kit#?` as the PR; add the number in a follow-up commit on the
same branch once `gh pr create` returns it.

This plan was the source of work for the kit repo until it was done (see
`.claude/project-profile.md` → **Plan**, which now names the plan that followed; 1.5 stays
here for its trigger). Build it with `kit-dev:work-step`: one step
per PR unless a step says otherwise, following CLAUDE.md's **Before opening a PR**.

## 1. Why

Four harvests have carried roughly 50 lessons from consuming repos into the kit and
produced two new skills (`db-integration-tests`, `add-package`) plus `mutate.sh`.
The two-repo bar kept one-off ideas out. Two weaknesses remain:

1. **New guidance is written before it's verified.** Every harvest PR's
   `/code-review` found about ten real problems. One rule (stopping Homebrew
   services) needed three review rounds, and kit-dev 0.5.0 shipped a flaw: plain
   `brew services stop` deletes the user's login registration. Reading the tool's
   help and source first would have caught it before any review.
2. **Everything after the merge is manual:** tagging releases, updating each repo's
   installs (auto-update didn't move them), cleaning up each repo's Kit candidates and
   template lines, writing handoffs for repos with an active session, and tracking
   deferred ideas in personal memory. A privacy slip (a draft PR body naming a
   consuming repo) was caught only by a permission check, because the forbidden-terms
   scan ran in the same command as the push.

## 2. Goals

- A kit change can't be pushed without the privacy scan, and can't merge without a
  version bump if it changes a plugin.
- Every command or tool behavior a skill recommends is checked against the tool's
  help, docs, or source before review, and behavior changes are trialled in a
  consuming repo before release.
- A harvest starts from a parsed list of new Kit candidates, not from reading diffs.
- After a release, one script brings every repo's installs current, and another
  prepares each repo's cleanup as a patch for that repo to apply.
- Deferred ideas live in the kit's local files, not in personal memory.

**Non-goals:** pushing or merging anything without the user's approval; changing
how consuming repos do their own work; cloud automation (the source repos are local).

## 3. Constraints (apply to every step)

- **The kit is public.** No consuming-repo names, paths, product names, private PR
  numbers, or commit hashes in files, commits, or PRs. Scripts read repo paths from
  the gitignored `.harvest-sources`. Evidence is described as "a consuming repo".
- **Never push, merge, or change repo settings without approval.** Scripts that
  change consuming repos' files create local branches or patches and print what to do
  next (4.1 changes only their plugin installs, and only when the user says to run it).
- **Never touch a branch someone is working on.** If a repo's checkout is on a
  feature branch, work in a throwaway worktree from its base branch. One exception:
  plugin installs (4.1) are recorded per project path, so they run in the checkout
  itself; the next rule keeps its files as they were.
- **Back up `.claude/settings.json` (and `settings.local.json`) before any `claude
  plugin install|update` and restore their original bytes afterwards** (the CLI can
  reorder them, and on a feature branch it would add keys the branch doesn't have).
  If the CLI changed their content, save its version and report it.
- **Scripts:** bash 3.2 compatible (macOS default), ShellCheck clean, fail closed,
  tested in a throwaway repo for each case they claim to handle, with the results in
  the PR's test plan.

## 4. Phases

### Phase 1: Guardrails that don't depend on memory

- [x] **1.1 One shared scan, and a pre-push hook that uses it.**
  - `scripts/scan-terms.sh <file>...` (or `-` for stdin): reads `.forbidden-terms`
    the way `check.sh` does (strips `# comments`, trims, skips blanks), and fails on
    any whole-word, case-insensitive match. `check.sh` calls it instead of its own
    loop. **It fails when `.forbidden-terms` is missing** outside CI.
    Why: the hand-typed `grep -inwFf .forbidden-terms <file>` used for PR bodies
    treats a line like `term  # note` as the literal pattern, so it misses that
    term. Three lines of the real file had inline comments. A rescan on 2026-11-30
    with comments stripped found no leak in any kit PR, commit message, or tracked
    file at any commit.
  - `scripts/hooks/pre-push`: reads the pushed ranges from stdin and scans the
    **pushed commits** (`git log -p <remote>..<local>`: messages and diffs) with
    `scan-terms.sh`, then runs `check.sh` on the working tree. Scanning only the
    working tree misses a term that a pushed commit adds and a later uncommitted edit
    removes. A one-time `scripts/install-hooks.sh` points `core.hooksPath` at a stub in
    the shared git dir, so every worktree uses it and a checkout without the hook
    script refuses the push. CLAUDE.md's **Before opening a PR** says to run it once
    per clone.
  - Done when (throwaway clone, scratch `.forbidden-terms` with an inline comment):
    a pushed commit adding a term is rejected; a term added and then reverted in the
    working tree but present in a pushed commit is rejected; a missing
    `.forbidden-terms` fails; a clean push passes. `git push --no-verify` is
    documented as "never".
- [x] **1.4 Scan PR text before it's posted.** PR titles and bodies never pass
  through `git push`, so the hook can't see them. Add a Claude Code `PreToolUse`
  hook in the kit's `.claude/settings.json` for Bash commands running `gh pr create`
  or `gh pr edit` that runs `scan-terms.sh` on the `--body-file` and the title, and
  blocks on a match. Check the hooks docs for the input shape first (Phase 2's rule).
  Until it exists, PR bodies are scanned with `scan-terms.sh <file>` in its own step.
  - Done when: a scratch `gh pr create --body-file` containing a term is blocked
    (tested with a dry-run command, not a real PR); a clean one passes.
- [x] **1.2 Version-bump check.** `scripts/check.sh` compares each
  `plugins/<plugin>/` against the **merge base** with `origin/main`. If any file under
  it changed and `plugin.json`'s version didn't, fail with the plugin name.
  - CI: `actions/checkout` fetches one commit, so `ci.yml` must fetch the base
    (`fetch-depth: 0`, or `git fetch origin main` before the check). Without it,
    every PR's `Kit checks` fails.
  - Locally: fetch first, or a stale `origin/main` gives false failures. With no
    `origin/main` at all: warn locally, fail in CI.
  - Done when: a scratch branch changing a skill without a bump fails; with a bump it
    passes; a docs-only change outside `plugins/` passes.
- [x] **1.3 Release tags from CI.** A workflow on push to `main` reads each
  `plugin.json` version, and creates and pushes `<plugin>--v<version>` for any version
  without a tag. Same conventions as `ci.yml` (SHA-pinned actions, timeout).
  - `permissions: contents: write` on this one job only (decision D1), the only
    exception to the read-only token rule. Document why in the workflow.
  - Done when: merging a version bump creates exactly that tag; a merge without a
    bump creates none; the workflow is idempotent if re-run.
  - CLAUDE.md **Releasing** drops the manual `claude plugin tag` step.

- [ ] **1.5 The forbidden-terms scan in CI (D7). Deferred 2026-12-02 (D8):** build it
  when work starts from a second machine, a cloud session, or the GitHub web editor.
  Until then every push comes from the one clone that has the hook. Today a push from a clone without
  the hook installed is checked by nothing. Store the terms in a repo secret and have
  `Kit checks` write them to a file outside the checkout and run the project-name
  scan (`FORBIDDEN_TERMS_FILE`), so `check.sh` no longer skips it on GitHub Actions.
  - The repo and its logs are public: the job prints **file names only**, never the
    matching line or the term. `scan-terms.sh` gets a mode for that.
  - A small script sets the secret from the local `.forbidden-terms`
    (`gh secret set`), so the two can't drift without someone noticing.
  - It detects a leak after the push, when the commit is already public. The
    pre-push hook stays the barrier; this covers the clone that never installed it.
  - Fork PRs get no secrets: the check says it was skipped there, and doesn't fail.
  - Done when: a scratch run with a planted term fails and its log shows the file
    name but not the term; a clean run passes; a run without the secret says so.

### Phase 2: Verify guidance before it ships

- [x] **2.1 "Check it against the tool" step.** Add to the `harvest` skill (section
  4) and to CLAUDE.md's **Before opening a PR**: every command, flag, or tool behavior
  a change recommends is checked against the tool's `--help`, official docs, or
  source **before** review. The PR's test plan lists how each was checked, and
  anything that couldn't be checked is marked unverified in the skill text itself.
  The profile's **PR body** line names the section too, because that line is what
  `kit-dev:work-step` builds the PR from.
  - Done when: all three files say it, and this step's own PR has a "Checked against
    the tool" section. (Observed later, not a gate: the next harvest PR has one.)
- [x] **2.2 Trial behavior changes before release.** A change to how a skill acts
  (commands it runs, what it stops or deletes, its order of steps), not just wording,
  gets one headless run with the working-tree plugin
  (`claude -p --plugin-dir <kit>/plugins/<plugin> --output-format stream-json --verbose`),
  and the PR records the tool calls that matter. Add this to CLAUDE.md and the
  `harvest` skill, with a script that summarizes the recording as a supporting file
  (`.claude/skills/harvest/summarize-run.sh`: bash and jq, which `check.sh` already
  needs and lints; no new language).
  - Where: a throwaway repo in the scratchpad when the behavior can be shown there;
    otherwise a throwaway worktree of a consuming repo, cut from its base branch.
    Never a consuming repo's own checkout (section 3).
  - How: `--permission-mode dontAsk` with an `--allowedTools` list for exactly what
    the trial needs, so nothing outside the list runs and every refusal is recorded;
    `--max-budget-usd`; `--no-session-persistence`.
  - The summary names the plugins the run loaded (name, source, version), so the PR
    shows the working-tree copy was the one under trial. It goes through
    `scripts/scan-terms.sh` before it is pasted into a PR: a recording made in a
    consuming repo holds its paths.
  - Done when: the script is in the repo and tested on a recorded run; CLAUDE.md
    says when a trial is required.
- [x] **2.3 Regression evals.** A small `claude plugin eval` suite in
  `plugins/kit-dev/evals/` for `kit-dev:run-locally` and `kit-dev:work-step`: does
  the skill trigger on its phrases, does it read the profile first, does it never use
  `brew services start`, does it ask before pushing. Run it before each kit-dev
  release.
  - Researched 2026-12-01 (docs: "Test plugins with evals"): a case is
    `evals/<case>/prompt.md` plus `graders/*.md`; each run starts in an empty
    directory, so a profile fixture needs `case.yaml` with a `scaffold_script` and
    the `--scaffold` flag; Bash exists only when the operator passes `--allow-tools`,
    and then really runs, in the OS sandbox. So the suite grants no Bash: cases
    grade which skill loads, what it reads, and the commands it proposes, and 2.2's
    trial run covers real execution.
  - The eval dir must sit inside the plugin, so a change to a case needs a version
    bump like any other plugin file. That's accepted: no exemption in `check.sh` or
    `release-tags.sh`.
  - Each run bills the account that runs it. `scripts/run-evals.sh` sets three
    runs per case and a `--max-cost-usd` ceiling. CI would need an API key as a repo secret: decision D5.
  - Done when: the suite runs locally and fails on a deliberately broken skill copy.
  - May become its own plan if the eval tooling needs more than one PR.

- [x] **2.4 A runnable test suite for the scripts (D6).** Phase 1's roughly 125
  throwaway-repo cases exist only as counts in PR text, so the next change to those
  scripts re-creates them by hand or goes untested. Add `scripts/tests/`, run by
  `check.sh` (so the pre-push hook and CI run it), with each case required to print
  its own message, as the PR test plans already demand.
  - One PR (the user asked for a single one): the harness; the two table-driven
    scripts, `scan-pr-text.sh` (hook input → allow or block) and `scan-terms.sh`; the
    scripts that need throwaway repos and remotes (`pre-push` with
    `install-hooks.sh`, `release-tags.sh`, and `check.sh` with the contract check);
    and `summarize-run.sh` on a small hand-made recording with no machine paths.
  - Not covered yet when 2.4 landed: `harvest-scan.sh`, `run-evals.sh`, and the
    scripts shipped inside skills. Since then `mutate.sh`, `check-installs.sh`, and
    `harvest-scan.sh` have cases; `run-evals.sh` and `publish-shots.sh` still don't.
  - The cases were never saved, so they are re-derived from the PR descriptions and
    the code. New script cases go into the suite from then on, not into PR text.
  - Done when: `check.sh` runs the suite; breaking each script in a scratch copy
    fails at least one case.

### Phase 3: Harvest as structured data

- [x] **3.1 Candidate IDs and status.** New Kit candidates format, documented in
  `template.md`'s comment:
  `- KC-<n> [<status>] YYYY-MM-DD (<kit skill, or "new">): <lesson>. Evidence: <...>`.
  `<n>` counts up per repo and is never reused. Status is `open`, `covered kit#<PR>`,
  `deferred`, or `declined` (the kit won't take it; it stays a project note). A
  covered line shrinks to `KC-<n> [covered kit#<PR>] <date> (<target>): <summary>`
  (no Evidence part); deferred and declined lines keep their evidence. No line is
  deleted, so no ID is reused. Two branches can pick the same ID; the harvest reports
  it, and the cleanup patch (4.3) renumbers the later line.
  `kit-dev:project-profile` gets **Apply a harvest report**, so applying a report has
  an owner before step 4.3 automates it. `kit-dev:wrap-up` writes
  the format and the `harvest` skill reads it and reports each line's new status.
  Minor kit-dev release (a template change).
  - Existing candidates get IDs during step 4.3's cleanup, not by hand.
  - Done when: the template, wrap-up, and harvest agree; `check.sh` still passes.
- [x] **3.2 `harvest-scan.sh` lists candidates (trimmed 2026-12-02, D8).** For each
  source, list the Kit candidates lines on its newest profile that are new or changed
  since the last harvest's tips: ID (or "no ID" for the old format), status, target,
  and the first words of the lesson. The file-diff output stays the main input: 3 of
  the 11 lessons in the first Phase 2 harvest came from a profile's Test section and a
  local skill, not from candidates.
  - A covered line shrunk to its summary doesn't count as changed.
  - Done when: a throwaway source repo with old-format, new-format, changed, shrunk,
    and unchanged lines produces the right list; malformed lines are listed, not
    dropped.
- [x] **3.3 Deferred-ideas ledger.** A gitignored `.harvest-ideas` file in the kit:
  one idea per block with a name, the proposed kit change, the evidence bar, and the
  repos that have shown evidence so far. `harvest-scan.sh` prints ideas that now meet
  their bar. Move the deferred ideas out of personal memory into it: the quality-gates
  skill, the kit-agents 0.2.0 agents, `mutate.sh` (occurrence field, tab escapes, a
  post-restore command), and the 2026-12-01 harvest's two (an authorization-matrix
  skill, a fail-closed environment check for test-only switches). Then delete those
  memory notes.
  - Done when: the scan flags an idea after a scratch source adds a matching
    candidate.
- ~~**3.4 Parallel sorting.**~~ Dropped 2026-12-02 (D8): sorting wasn't the slow part
  of a harvest; checking lessons against the tools was.

### Phase 4: Cross-repo sync after a release

- [x] **4.0 `check-installs.sh` refreshes by default (added 2026-12-02, D8).** Without
  `--refresh` it compares installs with a cached catalog: on 2026-12-02 it printed
  `ok` for all 18 installs across four repos while every one was behind (about nine
  releases in a day), with auto-update on. Make refreshing the default, with
  `--offline` to skip it and a status that says the catalog wasn't refreshed. A
  behavior change in kit-dev, so it gets script cases and a trial run.
  - Done when: with a stale cached catalog, the default run reports `BEHIND`;
    `--offline` reports against the cache and says so.
- [x] **4.1 `scripts/sync-installs.sh`, with the profile-drift report (4.2 folded in,
  D8).** For each repo in `.harvest-sources`, after one catalog refresh: back up
  `.claude/settings.json` and `settings.local.json`; list each enabled kit plugin's
  status with `plugins/kit-dev/skills/project-profile/check-installs.sh --tsv` (reused,
  not copied); run `claude plugin update` (or `install` if missing) at project scope
  from the repo's root; restore the settings files' original bytes; check again. A
  plugin installed at user scope is reported once, for the user to update. Each repo
  gets its own table, plus its profile headings and line labels (on its base branch)
  that `template.md` has and it lacks, or the reverse, and an older Kit candidates
  comment. A plugin `main` enables that the checkout's branch doesn't is reported as
  "enabled on the base branch only".
  - Run under bash, not zsh (zsh doesn't word-split unquoted variables; this bit a
    hand-run loop).
  - `--dry-run` prints what it would run and changes no repo and no install (it does
    refresh the cached catalog, and fetch).
  - It refuses to run while the kit's marketplace is registered from a local
    directory: that would install a working tree everywhere.
  - Done when: in a scratch config dir (`CLAUDE_CONFIG_DIR`) with fake installs,
    behind, missing, and current plugins end as `ok`, settings files are
    byte-identical afterwards, and a scratch profile missing **Scoped runs** and with
    an extra line is reported correctly.
- ~~**4.2 `scripts/profile-drift.sh`.**~~ Folded into 4.1 (D8): one report per repo,
  not two scripts.
- [x] **4.3 Cleanup report (simplified 2026-12-02, D8).** After a harvest merges:
  `scripts/harvest-cleanup.sh [--pr <n>]` writes, per repo, a patch for its profile
  that gives old-format lines IDs, sets the status of each line the harvest decided,
  and adds missing template lines as `<!-- TODO -->` placeholders. It writes the patch
  to the kit's gitignored `.harvest-state/`, and never touches the source repo: the
  user (or a session in that repo) applies it. Drops the branch-in-a-worktree and the
  active-session detection (D3): the one repo with candidates is usually mid-branch,
  and `claude agents --json` was the most fragile part of the plan.
  - Done when: for a scratch repo, the patch applies cleanly with `git apply` on its
    base branch and gives the expected lines; a line whose text changed since the
    harvest is reported, not overwritten.

### Phase 5: Cadence

- [x] **5.1 Session-start status in the kit repo.** A `SessionStart` hook in
  `.claude/settings.json` runs a quick read-only summary: new Kit candidates waiting,
  ideas that meet their bar, repos behind on installs (from a refreshed catalog, or
  marked as cached). Keep it under a second or two: cache the last full scan.
  - Built 2026-12-03 slightly differently: a count of agent-file commits since the
    last harvest stands in for new Kit candidates (counting candidates takes the
    scan's per-branch parse); only the ideas result is cached (`ideas.status`, from
    the last scan); installs are read against the cached catalog, with its date, and
    never called current for a repo that couldn't be checked. It takes under a
    second, so no other cache was needed.
- ~~**5.2 Scheduled local scan.**~~ Dropped 2026-12-02 (D8): nothing asks for a nudge
  outside sessions.

## 5. Decisions

| # | Question | Recommendation | Decision |
|---|---|---|---|
| D1 | Allow `contents: write` on the tag job (1.3)? | Yes, on that one job only | **Yes**, that job only (2026-11-30) |
| D2 | Change the Kit candidates format in every consuming repo (3.1, rolled out by 4.3)? | Yes | **Yes** (2026-11-30) |
| D3 | For a repo with an active session, a handoff file instead of a branch (4.3)? | Yes | **Yes**, a handoff file (2026-11-30) **Superseded by D8:** 4.3 writes a patch and never touches the repo |
| D4 | Scope: all five phases, or stop after 1 and 2 and reassess? | Build 1 and 2, then reassess at the next harvest | **Build 1 and 2, then reassess** (2026-11-30) |
| D5 | Run the eval suite (2.3) in CI? It needs an API key as a repo secret and bills on every run. | No for now: run it locally before each kit-dev release, and revisit once its cost and flakiness are known | **No for now**: run it locally before each kit-dev release (2026-12-01) |
| D6 | Keep each script's throwaway-repo cases as a runnable suite (`scripts/tests/`, run by `check.sh`)? Phase 1's ~125 cases exist only as counts in PR text, so the next change to those scripts re-creates them by hand or goes untested. | Yes, as a step before Phase 3, which adds more scripts | **Yes**, as step 2.4, before Phase 3 (2026-12-01) |
| D7 | Run the forbidden-terms scan in CI too, from a repo secret holding the terms? Today a push from a clone without the hook installed is checked by nothing. | Yes, if the terms may live in GitHub's secret store; the job must not print matches | **Yes**, as step 1.5; the job prints file names only (2026-12-01) |
| D8 | After Phases 1 and 2 and the first harvest that used them: what changes for Phases 3 to 5? | Evidence (2026-12-02): every install in every source repo was behind while `check-installs.sh` said `ok`; one repo holds all 38 Kit candidates, 5 with any status; 3 of 11 lessons came from outside candidates; checking against the tool changed 4 lessons, trial runs applied to 1 skill of 6, evals found nothing. So: add 4.0; fold 4.2 into 4.1; simplify 4.3 to a patch; trim 3.2; drop 3.4 and 5.2; defer 1.5; keep all of Phase 2 | **As recommended** (2026-12-02) |
| D9 | Update the consuming repos' installs now? | Not needed to keep building: no step depends on them. Update once, after 3.1 and 4.1 land | **Leave them alone until then** (2026-12-02); on 2026-12-03, until the plan is done, then in one sitting the user starts: installs (`sync-installs.sh`), a harvest, and its cleanup patches |

## 6. Order

Done: 1.1 → 1.4 → 1.2 → 1.3 → 2.1 → 2.2 → 2.3 → 2.4, then the reassessment (D8).

Then, after the reassessment: 3.1 → 4.0 → 3.2 → 3.3, which finishes Phase 3, then 4.1.

Then 4.3 and 5.1, which finish the plan.

Next, outside the plan: **one sync session (D9, the user's call):
`scripts/sync-installs.sh`, then a harvest whose decisions feed the first 4.3 patches.** 4.3 came before the update (changed
2026-12-03): it changes no repo, and doing it first means the repos are touched once. Phase 3 came before
4.1 (changed 2026-12-02): the source repos stay on hold until the kit is further along
(D9), so nothing waited on 4.1, and 4.3 reuses the candidate parser 3.2 built
(`scripts/kit-candidates.sh`). 1.5 waits for its trigger.

## 7. Progress log

| Date | Step | PR | Notes |
|---|---|---|---|
| 2026-11-30 | Plan written | kit#14 | Decisions D1–D4 made |
| 2026-11-30 | 1.1 scan-terms.sh + pre-push hook | kit#15 | 22 throwaway-repo cases after two high reviews (commit diffs, messages, file names and renames, ref names, tag messages, merges, binary-flagged files, `++ ` lines, rebase force-push, push to a URL, removal commits, linked worktree, a branch without the hook, check.sh on the pushed commit not the working tree); check.sh uses the shared scan |
| 2026-11-30 | 1.4 PR-text hook | kit#16 | PreToolUse hook on Bash; scans every gh publishing call (pr, issue, release, api writes, merge subjects) unless it is read-only or a single call with a literal --repo to another repo; scans the whole command; 71 scripted inputs after three high reviews (shell-style tokenizer); fork-remote case; live runs: blocked, allowed, exemption, and onFailure: block against a crashing hook. Scoped as a safety net for accidental leaks |
| 2026-11-30 | 1.2 version-bump check | kit#17 | CI passes KIT_BASE (PR: merge commit's first parent; push: the commit before); locally the merge base with origin/main; jq-parsed plain semver; every git call guarded; 20 throwaway-repo cases after two high reviews, each failure required to print its own message |
| 2026-11-30 | 1.3 release tags from CI | kit#18 | `Release tags` job on main: list (git+jq only) → create with claude plugin tag (no token) → push (token, git only); only commits on main; reuse detected by content; remote refs fetched to refs/kit-remote/; 12 throwaway-remote cases after two high reviews. First real run on merge (nothing to tag); first real tag on the next bump |
| 2026-12-01 | Plan review after Phase 1 | kit#19 | Phase 2 steps sharpened; decisions D5 to D7 opened |
| 2026-12-01 | 2.1 check it against the tool | kit#20 | A numbered step before review in CLAUDE.md, the harvest skill's section 4, and the profile's PR body line; test plans carry a "Checked against the tool" list |
| 2026-12-01 | 2.2 trial runs + summarize-run.sh | kit#21 | A numbered step before review; the summarizer (bash + jq) tested on two recorded runs (a throwaway repo with a denied call; a repo with the same plugin installed, where the working-tree copy replaced it) and on cut-short, errored, sub-agent, long-input, and non-recording inputs |
| 2026-12-01 | 2.3 regression evals | kit#22 | Five cases in `plugins/kit-dev/evals/` (run-locally: trigger, start a service, stop a service; work-step: next item, ask before push) and `scripts/run-evals.sh`. 5/5 on the real skills, three runs each; 2/5 on a copy with the brew and go-ahead rules broken. Local only until D5 |
| 2026-12-01 | Decisions D5 to D7 | kit#28 | Evals stay local; script test suite added as 2.4 and the terms scan in CI as 1.5, both ahead of the reassessment |
| 2026-12-01 | 2.4 script test suite | kit#29 | `scripts/tests/`: 213 cases in six files, run by `check.sh` (so the pre-push hook and CI); 23 deliberate breaks across the scripts, each caught. Phase 2 complete |
| 2026-12-02 | Reassessment (D8, D9) | kit#31 | Phase 3 to 5 revised from the first harvest with the Phase 2 process (kit#30): 4.0 added, 4.2 folded into 4.1, 4.3 simplified, 3.2 trimmed, 3.4 and 5.2 dropped, 1.5 deferred |
| 2026-12-02 | 3.1 candidate IDs and status | kit#31 | Template comment, wrap-up, and harvest agree on `KC-<n> [status]`; a trial run of wrap-up wrote `KC-10 [open]` after a mixed old/new section whose highest ID was KC-9 (the edit itself was refused: headless runs can't edit `.claude/`) |
| 2026-12-02 | 4.0 check-installs refreshes by default | kit#31 | Default refreshes, `--offline` labels `ok (cache)`, a failed refresh still reports against the cache and exits 2; 31 script cases, five breaks each caught; run for real in this repo: both ways reported `BEHIND` (kit-dev 0.5.1 vs 0.6.1) |
| 2026-12-02 | 3.2 candidates in the scan | kit#32 | `scripts/kit-candidates.sh` (parse, diff) and a "Kit candidates to read" list in `harvest-scan.sh`; read all 38 real lines of the one repo with candidates; the tests found that a first-ever candidate would never have been listed (an awk empty-file bug) |
| 2026-12-02 | 3.3 deferred-ideas ledger | kit#32 | `.harvest-ideas` (gitignored) with nine ideas: four from three personal-memory notes (then deleted), three deferred by the 2026-12-01 harvest, two the old plan named that had no note; the scan prints ideas that meet their bar. `harvest-scan.sh` and the parser get their first cases: 86, after two high reviews (every branch read against the union of harvested versions, remote HEAD skipped, ID clashes within and across branches, a squash-merge, patterns matched against candidate text only). Phase 3 complete |
| 2026-12-02 | 4.1 sync-installs (with 4.2) | kit#34 | `scripts/sync-installs.sh`, `scripts/lib/repo.sh` (helpers shared with `harvest-scan.sh`), and `check-installs.sh --tsv` (kit-dev 0.8.0); 41 cases against a fake config dir and a stub CLI, plus 6 for `--tsv`, after a high review and the consistency agent (settings always restored, user-scope plugins reported once, a local marketplace refused, the after-check failing closed, prompts given no stdin). A dry run against the four source repos changed no repo: 18 updates listed, one plugin enabled on a base branch only, each profile's drift. The real run waits for the user (D9) |
| 2026-12-03 | 4.3 cleanup patches | kit#35 | `scripts/harvest-cleanup.sh` turns the decisions file the harvest skill now writes into a patch per repo, made against its default branch and checked to apply in a scratch copy; never changes the repo. `kit-candidates.sh parse --lines` gives it line numbers. 52 cases after a high review and the consistency agent (the decisions file found by the scan's id, decisions already applied recognized, no stale patch after a failure, the user's git config kept out of the patch, a base-commit line, template order kept, and the scan no longer re-listing lines that only gained an ID). Trial on real data (read-only): the 2026-12-01 harvest's 15 decisions for one source repo all matched; 38 lines got IDs, two TODO template lines and the current comment added |
| 2026-12-03 | 5.1 session-start status | kit#36 | `scripts/kit-status.sh` (local data only, about 0.75 s on the four source repos) as a `SessionStart` hook on startup: `systemMessage` for the user, `additionalContext` for the session with no repo names (per the hooks docs); `harvest-scan.sh` records the ideas that met their bar; `AGENT_PATHS` and `valid_tips` shared in `scripts/lib/repo.sh`. 27 cases (and 2 for the ideas record) after a high review and the consistency agent; a headless session in this repo showed the hook fire and the session answer from its summary. The plan is done apart from 1.5; the profile names no active plan |
