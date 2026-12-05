# Project profile

<!--
Read by agent-skills-kit skills and agents (every kit plugin).
Facts about THIS repo only: commands, ports, paths, conventions. The workflows
live in the kit. Keep the headings; write "n/a" for anything that doesn't apply
rather than deleting the section, so skills can tell "not applicable" from
"not filled in yet".
-->

## Stack

<!-- One or two lines: language, framework, app type (static site, SPA, server app, monorepo).
For a monorepo, also: the workspace tool and package globs, the task runner, where the
shared configs live, the package naming scope, and a reference package to copy. -->

## Run

- **Start:** <!-- e.g. `npm run dev`; note whether it stays in the foreground -->
- **Ready check:** <!-- e.g. `curl -sf http://localhost:5173/` -->
- **Port:** <!-- default port, and whether it falls back to the next free one -->
- **Status / stop:** <!-- for EACH server (dev, preview, ...): a status command if it can run detached, and how to stop it, e.g. "stop the background task; npm forks a child, so free the port too" -->
- **Services:** <!-- databases, queues, etc. with start/ready/stop commands (for Homebrew: `run` to start and `stop --keep` to stop, per kit-dev:run-locally, never `start` or plain `stop`), the version (match CI and production), how tests get their database or other resources (the harness), the prefix for throwaway test resources plus a leak check, and the fixed ones that should remain; "n/a" if none -->
- **Production build:** <!-- e.g. `npm run build`; anything only validated at build time -->
- **Worktree setup:** <!-- what a fresh `git worktree` of this repo needs. Before install: gitignored files to copy (`.env`). After install, before the baseline: code to generate, dev-server marker files to remove. Also list directories that must never be symlinked in (e.g. Composer's `vendor/`); "n/a" if a plain install is enough -->
- **Quirks:** <!-- things that have bitten agents before -->

## Test

- **Baseline (all gates):** <!-- one command chain that must be green before and after a change -->
- **Unit / one test:** <!-- full suite, and how to run a single file or name -->
- **Scoped runs:** <!-- monorepos: every gate for one package, and for changed packages only; the task runner's continue / no-cache flags; "n/a" for a single package -->
- **E2E:** <!-- command, what it serves against, port -->
- **Types / lint / format:** <!-- each command, check-only variants; the level or rule set, and any baseline or suppressions file (which may only shrink) -->
- **Generated code:** <!-- what's generated and gitignored (route types, API clients), and the ONE script both the local build and CI run to generate it; "n/a" if none -->
- **Mutation testing:** <!-- e.g. Infection, Stryker, and how its coverage driver is installed (PCOV, Xdebug) if it needs one; "n/a" if none -->
- **Test locations:** <!-- dirs for unit, feature, e2e, fixtures -->

## Plan

- **Source of work:** <!-- e.g. docs/ROADMAP.md, a handoff doc, GitHub issues -->
- **Picking the next item:** <!-- e.g. "first unticked item in the lowest unfinished phase" -->
- **Done when:** <!-- where acceptance criteria live -->
- **Conventions skill:** <!-- a local skill with fixed decisions to load alongside, or "n/a" -->

## Branching

- **Base branch:** <!-- e.g. main, develop -->
- **Branch names:** <!-- e.g. feature/<slug>, fix/<slug>, chore/<slug> -->
- **Merge method:** <!-- merge commit, squash, or rebase (affects .git-blame-ignore-revs hashes) -->
- **Stacked PRs:** <!-- allowed? how to note them -->
- **PR body:** <!-- required sections, e.g. what changed / how verified / screenshots -->

## Browser

- **Harness:** <!-- e.g. Playwright CLI specs in tests/browser/, browser MCP tools (from the client, or a project-scoped server in .mcp.json, pinned), both, or neither (the user checks by eye) -->
- **URLs / accounts:** <!-- pages worth checking, how to log in (never put secrets here) -->
- **Viewports / themes:** <!-- e.g. 1280 and 390 wide, light and dark -->
- **Stale-build guard:** <!-- how the harness refuses to check old built assets, and the opt-in for intentional build checks; "n/a" if none -->
- **PR screenshots:** <!-- how images get into PRs; default is the kit's publish-shots.sh (secret gist per PR). Never commit them to the repo -->
- **Tool quirks:** <!-- known hangs, interrupted results, workarounds -->

## CI

- **Workflows:** <!-- .github/workflows files, what each runs, and how long a normal run takes -->
- **Required checks:** <!-- names that must pass before merge -->
- **Artifacts:** <!-- what each workflow uploads (reports, traces, screenshots) and under which name; "n/a" if none -->
- **Lighthouse / perf budgets:** <!-- command, config, port, budgets, the pages audited, and any agreed exceptions; "n/a" if none -->
- **CI quirks:** <!-- behavior that differs from a local run (services, env, timeouts, flaky steps) and things that have bitten agents before -->

## Dependencies

- **Package managers / lockfiles:** <!-- e.g. npm (package-lock.json), composer (composer.lock) -->
- **Upgrade policy:** <!-- grouping, cadence, how majors are scheduled -->
- **Held packages:** <!-- pkg@version: why it's held, and the exact condition to re-check; workarounds it forced and where -->
- **Tooling traps:** <!-- bumps that need an extra step (e.g. reinstall browsers, regenerate files) -->

## Kit candidates

<!--
General lessons from this repo that could improve the shared kit skills. The
wrap-up skill adds them; the kit's harvest step reads them, brings each one into the
kit without project names, and reports the new status of each line it decided.

Format, one line each:
  - KC-<n> [<status>] YYYY-MM-DD (<kit skill, or "new">): <lesson>. Evidence: <commit/PR/what happened>

<n> counts up in this file: the next ID is one more than the highest here. Two
branches can pick the same number at once; the harvest renumbers the later line.
Status is one of:
  open               waiting for a harvest
  covered kit#<PR>   the kit took it in that PR
  deferred           the kit is waiting for evidence from another repo
  declined           the kit won't take it; it stays a note for this repo
A covered line shrinks to
  - KC-<n> [covered kit#<PR>] YYYY-MM-DD (<target>): <one-line summary>
with no Evidence part: the kit now holds the lesson. Deferred and declined lines keep
their evidence (a later harvest weighs it, and a declined line stays this repo's
note). Never delete a line, so its ID isn't reused. Lines in the older
format (no ID) are still read; they get IDs when a harvest's report is applied.
-->

none yet
