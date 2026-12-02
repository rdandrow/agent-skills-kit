# Plan: a safer, less manual harvest loop

Status: **approved: build Phases 1 and 2, then reassess** (decision D4). Started
2026-11-30. Tick a step's checkbox and add its **Progress log** row in the PR that
completes it; add the PR number in a follow-up commit on the same branch once
`gh pr create` returns it.

This plan is the source of work for the kit repo until it's done (see
`.claude/project-profile.md` → **Plan**). Build it with `kit-dev:work-step`: one step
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
  prepares each repo's cleanup (or a handoff, if a session is active there).
- Deferred ideas live in the kit's local files, not in personal memory.

**Non-goals:** pushing or merging anything without the user's approval; changing
how consuming repos do their own work; cloud automation (the source repos are local).

## 3. Constraints (apply to every step)

- **The kit is public.** No consuming-repo names, paths, product names, private PR
  numbers, or commit hashes in files, commits, or PRs. Scripts read repo paths from
  the gitignored `.harvest-sources`. Evidence is described as "a consuming repo".
- **Never push, merge, or change repo settings without approval.** Scripts that
  touch consuming repos create local branches and print what to do next.
- **Never touch a branch someone is working on.** If a repo's checkout is on a
  feature branch, work in a throwaway worktree from its base branch.
- **Back up `.claude/settings.json` before any `claude plugin install|update` and
  restore it afterwards** (the CLI can reorder it, and on a feature branch it would
  add keys the branch doesn't have).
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

- [ ] **1.5 The forbidden-terms scan in CI (D7).** Today a push from a clone without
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
  - Not covered yet: `harvest-scan.sh`, `run-evals.sh`, and the scripts shipped
    inside skills (`mutate.sh`, `check-installs.sh`, `publish-shots.sh`).
  - The cases were never saved, so they are re-derived from the PR descriptions and
    the code. New script cases go into the suite from then on, not into PR text.
  - Done when: `check.sh` runs the suite; breaking each script in a scratch copy
    fails at least one case.

### Phase 3: Harvest as structured data

- [ ] **3.1 Candidate IDs and status.** New Kit candidates format in
  `template.md`'s comment:
  `- KC-<n> [open] YYYY-MM-DD (<kit skill, or "new">): <lesson>. Evidence: <...>`,
  where `<n>` increments per repo and status is `open`, `covered: kit#<PR>`, or
  `deferred`. `kit-dev:wrap-up` and the `harvest` skill use it. Minor kit-dev release
  (a template change).
  - Existing candidates get IDs during Phase 4's cleanup, not by hand.
  - Done when: the template, wrap-up, and harvest agree; `check.sh` still passes.
- [ ] **3.2 `harvest-scan.sh` parses candidates.** For each source, extract the Kit
  candidates section from the newest profile on any branch, parse each line (ID,
  status, date, target, lesson, evidence; tolerate the old un-ID'd format), and print
  a table of entries that are new or changed since the last harvest's tips. Keep the
  existing file-diff output.
  - Done when: a throwaway source repo with old-format, new-format, changed, and
    unchanged candidates produces the right table; malformed lines are listed, not
    dropped.
- [ ] **3.3 Deferred-ideas ledger.** A gitignored `.harvest-ideas` file in the kit:
  one idea per block with a name, the proposed kit change, the evidence bar, and the
  repos that have shown evidence so far. `harvest-scan.sh` prints ideas that now meet
  their bar. Move the current memory notes into it (quality-gates skill, kit-agents
  0.2.0 agents, `mutate.sh` occurrence field, API error boundaries, health checks and
  DB pools), then delete those memory notes.
  - Done when: the scan flags an idea after a scratch source adds a matching
    candidate.
- [ ] **3.4 (Optional) Parallel sorting.** The `harvest` skill may hand each source's
  parsed candidates to `kit-agents:codebase-auditor`-style sub-agents to propose a
  sort (fold / new skill / skip), following `kit-agents:delegate`'s verification
  rules before anything is written.

### Phase 4: Cross-repo sync after a release

- [ ] **4.1 `scripts/sync-installs.sh`.** For each repo in `.harvest-sources`: back up
  `.claude/settings.json`; for each enabled kit plugin, `claude plugin update` (or
  `install` if missing); restore the backup; run
  `plugins/kit-dev/skills/project-profile/check-installs.sh` (reuse it, don't copy
  it); print a
  table of plugin × repo. Handle a checkout whose branch doesn't enable a plugin
  `main` enables (report it as "enabled on the base branch only").
  - Run under bash, not zsh (zsh doesn't word-split unquoted variables; this bit a
    hand-run loop).
  - Done when: in a scratch config dir (`CLAUDE_CONFIG_DIR`) with fake installs,
    behind, missing, and current plugins end as `ok`, and settings files are
    byte-identical afterwards.
- [ ] **4.2 `scripts/profile-drift.sh`.** Compare each repo's profile headings and
  line labels (on its base branch) with `template.md`, and list missing or unknown
  ones per repo.
  - Done when: a scratch profile missing **Scoped runs** and with an extra line is
    reported correctly.
- [ ] **4.3 `scripts/harvest-cleanup.sh`.** After a harvest merges: for each repo,
  in a throwaway worktree from its base branch, create a local branch that marks
  covered candidates `covered: kit#<PR>` (assigning IDs to old-format lines) and adds
  missing template lines as `<!-- TODO -->` placeholders for a session to fill. If
  `claude agents --json` shows an active session in that repo (decision D3), write a
  handoff file instead of a branch. Never push. `claude agents --json` was observed
  on 2026-11-30 to list running sessions with `pid`, `cwd`, `kind`, and `status`;
  re-check its output shape when building 4.3, and fail closed (treat the repo as
  busy) if it errors or the shape differs.
  - Done when: a scratch repo gets the expected branch; a scratch repo with a fake
    active session gets a handoff file and no branch.

### Phase 5: Cadence

- [ ] **5.1 Session-start status in the kit repo.** A `SessionStart` hook in
  `.claude/settings.json` runs a quick read-only summary: new Kit candidates waiting,
  ideas that meet their bar, repos behind on installs. Keep it under a second or two:
  cache the last full scan.
- [ ] **5.2 (Optional) Scheduled local scan.** A weekly local scheduled task that
  runs the same summary and leaves a note, if the user wants a nudge outside
  sessions.

## 5. Decisions

| # | Question | Recommendation | Decision |
|---|---|---|---|
| D1 | Allow `contents: write` on the tag job (1.3)? | Yes, on that one job only | **Yes**, that job only (2026-11-30) |
| D2 | Change the Kit candidates format in every consuming repo (3.1, rolled out by 4.3)? | Yes | **Yes** (2026-11-30) |
| D3 | For a repo with an active session, a handoff file instead of a branch (4.3)? | Yes | **Yes**, a handoff file (2026-11-30) |
| D4 | Scope: all five phases, or stop after 1 and 2 and reassess? | Build 1 and 2, then reassess at the next harvest | **Build 1 and 2, then reassess** (2026-11-30) |
| D5 | Run the eval suite (2.3) in CI? It needs an API key as a repo secret and bills on every run. | No for now: run it locally before each kit-dev release, and revisit once its cost and flakiness are known | **No for now**: run it locally before each kit-dev release (2026-12-01) |
| D6 | Keep each script's throwaway-repo cases as a runnable suite (`scripts/tests/`, run by `check.sh`)? Phase 1's ~125 cases exist only as counts in PR text, so the next change to those scripts re-creates them by hand or goes untested. | Yes, as a step before Phase 3, which adds more scripts | **Yes**, as step 2.4, before Phase 3 (2026-12-01) |
| D7 | Run the forbidden-terms scan in CI too, from a repo secret holding the terms? Today a push from a clone without the hook installed is checked by nothing. | Yes, if the terms may live in GitHub's secret store; the job must not print matches | **Yes**, as step 1.5; the job prints file names only (2026-12-01) |

## 6. Order

1.1 → 1.4 → 1.2 → 1.3 → 2.1 → 2.2 → 2.3 → 2.4 → 1.5, then **stop and reassess** with
the user (D4) before 3.1 → 4.1 → 4.2 → 3.2 → 3.3 → 4.3 → 5. Steps marked "(Optional)" are
skipped unless the user asks. Phases 1 and 2 address what caused real trouble; 1.1
and 1.4 come first because they guard every later push. In Phases 3 to 5, 3.1 (the
ID format) lands before 4.3, which applies it, and 4.1 comes early because it saves
the most time.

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
| 2026-12-01 | 2.4 script test suite | (pending) | `scripts/tests/`: 213 cases in six files, run by `check.sh` (so the pre-push hook and CI); 23 deliberate breaks across the scripts, each caught. Phase 2 complete |
