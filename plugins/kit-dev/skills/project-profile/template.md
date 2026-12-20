# Project profile

<!--
Read by agent-skills-kit skills and agents (every kit plugin).
Facts about THIS repo only: commands, ports, paths, conventions. The workflows
and guidance live in the kit's skills. Keep the headings; write "n/a" for anything that doesn't apply
rather than deleting the section, so skills can tell "not applicable" from
"not filled in yet".
-->

## Stack

<!-- One or two lines: language, framework, app type (static site, SPA, server app, monorepo).
For a monorepo, also: the workspace tool and package globs, the task runner, where the
shared configs live, the package naming scope, and a reference package to copy. -->

- **Published formats:** <!-- each file format other programs or people read or write (a config file, a lock file, a log or event line, an export, a saved file the app reads back): its schema, doc, type in code, tests, and the rule for when its version changes; "n/a" if none -->

## Run

- **Start:** <!-- e.g. `npm run dev`; note whether it stays in the foreground -->
- **Ready check:** <!-- e.g. `curl -sf http://localhost:5173/` -->
- **Port:** <!-- default port, and whether it falls back to the next free one -->
- **Status / stop:** <!-- for EACH server (dev, preview, ...): a status command if it can run detached, and how to stop it, e.g. "stop the background task; npm forks a child, so free the port too" -->
- **Services:** <!-- databases, queues, etc. with start/ready/stop commands (for Homebrew: `run` to start and `stop --keep` to stop, per kit-dev:run-locally, never `start` or plain `stop`), the version (match CI and production), how tests get their database or other resources (the harness), the prefix for throwaway test resources plus a leak check, and the fixed ones that should remain; "n/a" if none -->
- **Production build:** <!-- e.g. `npm run build`; anything only validated at build time -->
- **Images:** <!-- container images this repo builds: each Dockerfile, the build command, the test that runs inside a built image and as which user, the platforms, and the registry; "n/a" if none -->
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
- **Audit fixes:** <!-- where kit-dev:audit-pr puts fixes once the user asks for them: the audited PR's own branch (the default), a branch of their own, or report only -->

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

## Audit

<!-- For kit-dev:audit-pr: auditing a PR or branch another session wrote. -->

- **Gates:** <!-- what an audit runs beyond Test → Baseline (an e2e or desktop suite), and that it names each one it skipped -->
- **Lenses:** <!-- checks this repo adds to audit-pr's own list, each with the finding that led to it; "n/a" until the first one -->
- **Probes:** <!-- the cheapest ways to reproduce a suspected bug here: a scratch script that imports a module, and how to run it; a faked native bridge in the browser; "n/a" if none -->
- **Report:** <!-- the audit report is a new PR comment headed "Audit report", posted once the user has answered its decisions; write "chat only" to keep it off the PR unless the user asks; say so if the post needs a go-ahead of its own -->
