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

### Phase 2: Verify guidance before it ships

- [ ] **2.1 "Check it against the tool" step.** Add to the `harvest` skill (section
  4) and to CLAUDE.md's **Before opening a PR**: every command, flag, or tool behavior
  a change recommends is checked against the tool's `--help`, official docs, or
  source **before** review. The PR's test plan lists how each was checked, and
  anything that couldn't be checked is marked unverified in the skill text itself.
  - Done when: both files say it; the next harvest PR's test plan has a "Checked
    against the tool" section.
- [ ] **2.2 Trial behavior changes before release.** A change to how a skill acts
  (commands it runs, what it stops or deletes, its order of steps), not just wording,
  gets one headless run in a consuming repo with
  `claude -p --plugin-dir <kit>/plugins/<plugin> --output-format stream-json`, and the
  PR records the tool calls that matter. Add this to CLAUDE.md and the `harvest`
  skill, with the stream-json summary snippet as a supporting file
  (`.claude/skills/harvest/summarize-run.py` or similar).
  - Done when: the snippet is in the repo and tested on a recorded run; CLAUDE.md
    says when a trial is required.
- [ ] **2.3 Regression evals (research first).** Read the `claude plugin eval` docs,
  then write a small suite for `kit-dev:run-locally` and `kit-dev:work-step`: does
  the skill trigger on its phrases, does it read the profile first, does it never use
  `brew services start`, does it ask before pushing. Run it before each kit-dev
  release, in CI if the tool supports it.
  - Done when: the suite runs locally and fails on a deliberately broken skill copy.
  - May become its own plan if the eval tooling needs more than one PR.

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

## 6. Order

1.1 → 1.4 → 1.2 → 1.3 → 2.1 → 2.2 → 2.3, then **stop and reassess** with the user
(D4) before 3.1 → 4.1 → 4.2 → 3.2 → 3.3 → 4.3 → 5. Steps marked "(Optional)" are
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
| 2026-11-30 | 1.3 release tags from CI | (pending) | `Release tags` job after `Kit checks` on main (and manual runs on main); tags only at main's tip; claude plugin tag (annotated, validated); reuse detected by plugin content since the tag; token scoped to git push (CLI never sees it); 11 throwaway-remote cases after a high review. First real run on merge (nothing to tag); first real tag on the next bump |
