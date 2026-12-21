---
name: dependency-upgrades
description: Review and merge Dependabot PRs, clear audit findings (npm audit, composer audit), choose versions when adding a dependency, and run planned major upgrades one package at a time. Use when a Dependabot PR or alert needs handling, when asked to "update dependencies" or fix audit findings, when adding a package or GitHub Action, and when the plan schedules a major upgrade.
---

Read **Dependencies**, **Test**, **Branching**, and **Run** (for **Worktree setup**) in `.claude/project-profile.md` for
the package managers, lockfiles, upgrade policy, held or pinned packages (and why),
and the baseline command. Known traps for specific packages belong in the profile's
**Dependencies** section, not here. If the profile is missing or those sections aren't filled in, use `kit-dev:project-profile` (if it's enabled) or ask the user. Don't guess.

A PR's checks only mean something once they've actually run. Confirm with
`gh pr checks <n>`, and don't assume.

**Green CI isn't triage.** CI shows the suite passed, not that the bump is safe to take.
Every Dependabot PR gets step 1's triage, and the result is posted on the PR (step 2's
**Record**) before anyone merges it, or before it's closed or left open on purpose. The
table below sets how much verification each kind needs.

Work in the scratchpad (`$SCRATCH` below: the session's scratchpad, or a `mktemp -d` whose
path you write into each command, as a variable doesn't outlive one). Never empty.

## 1. Triage the PR

```sh
gh pr view <n> --json title,files,body -q '.title, (.files[].path)'
gh pr checks <n>
gh pr diff <n> --name-only
gh pr diff <n> | awk '/^diff --git/{p = /(package|composer|pyproject)\.(json|toml)$/} p'   # constraint changes
```

Merging is always the user's call: every "merge" below means "with the user's go-ahead".

| PR kind | Handling |
|---|---|
| Security update | First priority. Read the linked advisory, then step 2. If it's a major bump, also follow section 4 (guide, grep, config diff) on the Dependabot PR itself. |
| Grouped minor/patch, no build tooling | Green checks (a job cancelled or still queued isn't one: `watch-pr-ci` step 2) plus a changelog skim. Record that, then merge (with the user's go-ahead). Local verification is optional. |
| Grouped minor/patch touching build tooling or the framework (bundler, CSS tooling, framework packages, test runner) | Step 2, then merge. |
| A tool that *runs checks* (linter, type-checker, validator, a CLI used by CI) | Step 2, and run **both versions** on the same tree and diff the full output, warnings included. A new version can pass while changing what it reports; one that reports many new errors goes through `quality-gates` (fix, or a baseline that only shrinks), never new suppressions. "Before" is the version the base branch's lockfile installs, not the bottom of the manifest range. If both print nothing, plant a known violation in a scratch file and confirm both report it the same way, or the matching empty output proves nothing. |
| A major bump of a test-matcher or test-setup library | Step 2, plus a probe in step 2's worktree (it checks that the library loads, not what a test is worth): invert one assertion and confirm the tests fail with the matcher's own error. A green suite can't tell working matchers from ones that silently stopped loading. |
| Grouped major | Don't merge a group of majors as is. Record why, then leave it open until it's scheduled and follow section 4, one major per PR. |

Don't let minor/patch PRs pile up. Dependabot stops opening PRs at its open-PR limit.

**Which test tiers can see this bump?** Green tests only count if they could have
caught a regression in what changed. From the profile's **Test** section, pick the
tiers that can: typecheck and lint for types and lint tools; the unit suite plus the
inverted-assertion probe above for test libraries; e2e and visual checks
(`kit-browser:browser-check`, if it's enabled) for rendering, UI, CSS, and build
tooling; integration tests against a real database for drivers and ORMs. When a
needed tier doesn't exist yet, say so in the record and run the manual check that
stands in for it (in one repo, unit tests ran a canvas library mocked under jsdom).

## 2. Verify locally

Prefer a throwaway worktree in the scratchpad, so your own checkout and its installed
dependencies are never touched. Fetch the PR head without creating a local branch.
That way a later `@dependabot rebase` (a force-push) can't clash with a stale `pr-<n>`
branch:

```sh
# $W stands for $SCRATCH/pr-<n>: write that path out in each command (no variable lasts)
git worktree prune                                  # clear entries left by a wiped scratchpad
git fetch origin pull/<n>/head && git worktree add --detach "$W" FETCH_HEAD
# Run the install and baseline in ONE command, in a subshell. A `cd` on its own line
# may not carry over to the next shell call, and then the install would run in your
# own checkout.
(cd "$W" && <install from lockfiles exactly> && <baseline from the profile> && <production build>); rc=$?
git worktree remove --force "$W"; echo "baseline exit=$rc"   # always clean up, pass or fail
```

`<install>` means installing exactly from the lockfiles: `npm ci`, `composer install`,
`uv sync --frozen`. Never `npm install`. Before you start, check that the ports the
baseline uses are free.

A fresh worktree has none of the gitignored local files: `.env`, local config,
generated code, certificates. Apply the profile's **Run → Worktree setup** before the
baseline (or, if that line is missing, work it out from **Run** and **Test** and add
it). If the baseline can't run without state you can't reproduce, verify in your own
checkout instead (see below) and say so in the record.

For tooling or framework changes, also run the app (`kit-dev:run-locally`) and use
`kit-browser:browser-check` on the key pages (each if it's enabled). For CSS, UI-library, or build-tool bumps,
use its before/after comparison against the base branch and read the diff.

**If you used `gh pr checkout` in your own checkout instead**, go back to the previous
branch afterwards and reinstall its dependencies. Otherwise `node_modules/` and
`vendor/` keep the PR's versions, and later test results won't match that branch's
lockfiles.

**Record** the triage as a PR comment before anyone merges:

- the kind
- what you ran, with pass counts, and CI's result on the head, with its SHA and run link: each check, a job that didn't run named as that (`watch-pr-ci` step 2; its step 3 says this comment, not the PR's body, is where they go)
- what differed (for check-running tools, the output diff; for a browser comparison, its screenshot links, published as `kit-browser:browser-check` section 4 says, if it's enabled and the user agrees, or else what the diff showed)
- a changelog note
- the verdict

This makes "it was checked" visible instead of assumed. For a blocked major, the
comment also says what blocks it and where the hold is recorded.

**Out of date after another merge?** When the base branch requires PRs to be up to
date, comment `@dependabot rebase`. Don't use "Update branch" or push to a Dependabot
branch yourself: once anyone else pushes, Dependabot stops rebasing or updating that
PR. Then wait for CI on the new head commit before merging. The rebase is a
force-push some time later: note `gh pr view <n> --json headRefOid` before you
comment, wait in a bounded background loop until it changes (like
`kit-ci:watch-pr-ci` step 1's, with `--branch` from `headRefName` and `--commit` the
new SHA; if no run appears, comment `@dependabot rebase` again, never push), then
watch that run. A rebase re-resolves the lockfile: save `gh pr diff <n>` when you
verify, and compare its version lines after. If they match, CI green on the new head
(as `watch-pr-ci` step 2 counts it, recorded in a new comment with that SHA) is enough; if a resolved version changed, run the local baseline again.

If something fails, don't patch around it on the Dependabot branch. Record why, then
either split the fix into its own PR or tell Dependabot to skip it:
`@dependabot ignore this minor version` (or `this major version`, `this dependency`).
On grouped PRs, name the package: `@dependabot ignore <pkg> minor version`. Use
`@dependabot rebase` to refresh a PR, or `@dependabot recreate` to start it over.
These commands change over time, so check GitHub's docs if one isn't recognized.

## 3. Adding a new dependency

Choosing a version when a package is first added is the same decision as an upgrade,
made earlier. Check before you pin:

1. **Read the registry, not memory.** `npm view <pkg> version peerDependencies engines`
   (or `composer show -a <pkg>`, `pip index versions <pkg>`). The latest release may be
   newer than your training data, or blocked by something else in the tree. One
   example: a linter plugin capped the compiler below its latest major. Another: a test
   runner's new major needs its bundler installed explicitly as a peer.
2. **Check peers and engines against what's already installed**, and against the
   runtime pinned in the repo (`.nvmrc`, `engines`). Types packages for the runtime
   (`@types/node`) follow the runtime's major, not their own latest.
3. **Declare it in the package that uses it.** In a monorepo, every tool a package's
   scripts and tests run is listed in that package, not borrowed from the root.
4. **For GitHub Actions**, read the action's inputs at the tag you pin (its
   `action.yml` at that SHA), not the README on its default branch. **For a base
   image** (`FROM`), pin and watch it as `ci-github-actions` **Conventions** says.
5. **Record every hold** at the moment you make it: the profile's
   **Dependencies → Held packages** line (version, reason, re-check condition), plus a
   matching Dependabot `ignore` if the hold must survive grouped updates. A review that
   finds a missing hold later means step 5 was skipped.
6. **Install it the way CI will** before pushing: `CI=true <pm> install` with the
   frozen-lockfile flag (`pnpm install --frozen-lockfile`, `npm ci`). Some package
   managers only warn locally about things CI-mode rejects. One example: a package
   manager that warns about a new dependency's unreviewed install scripts, but fails
   the CI install on them. Settle it in the repo's config (allow or deny those scripts
   explicitly), not with a CI-only flag.
7. **Check the release age.** Never pin "latest" without looking at when it was
   published: in one repo, "latest" was a few hours old (three releases that day), and
   earlier picks were 1 to 4 days old. Prefer the newest release that has been out for
   a few days, and enforce it where the tooling allows:
   - the package manager's minimum release age (pnpm `minimumReleaseAge`), **set
     explicitly**. In one repo, pnpm's non-strict default quietly added the too-new
     version to its exclusion list during install, switching the check off exactly
     where it mattered.
   - a matching Dependabot `cooldown` (version updates only; security updates skip
     it, so a fresh security fix can still fail the package manager's age check: see
     **Watch for**)
   - when turning it on in an existing repo, lower each too-new direct range to its
     newest mature release and re-resolve the lockfile, rather than exempting dozens
     of transitive packages. Never script exemptions in a loop.
8. **Check what the package ships besides code.** Some package managers can link
   *agent skills* shipped inside dependencies into the repo's skill folders (pnpm
   reports them as "awaiting approval: skills"). Those become instructions for coding
   agents, written by a third party. Keep them off by default repo-wide (pnpm: in
   `pnpm-workspace.yaml`, a `skills:` key with `dirs: []` nested under it), and opt in
   per package only after reading what it ships. The same goes for install scripts (step 6).

## 4. Major upgrades

Do one major per PR, on a `chore/upgrade-<pkg>-<version>` branch, using
`kit-dev:work-step` (if it's enabled) for the PR mechanics.

1. **Read the official upgrade guide and changelog** for the target version before
   changing anything. These versions are probably newer than your training data, so
   don't upgrade from memory.
2. **List what the guide says changes for this codebase.** Grep for each removed or
   renamed API, config key, and middleware.
3. **Bump only that package and its required companions** (for example a framework
   plus its adapter, or a test runner plus its plugins).
4. **Diff the repo's config against the package's new defaults**, read-only, and port
   only what the guide requires. Never re-publish or overwrite config with `--force`,
   which destroys the repo's customizations.
5. **Regenerate generated files** (route types, codegen). Update snapshots only when
   you understand the change, never blindly.
6. **Run the full baseline**, in both parallel and serial modes if the suite has both,
   plus a run-locally smoke check.
7. **In the PR body** (for an open PR, start from its current body:
   `gh pr view <n> --json body -q .body`; never post a fresh one), link the upgrade guide, list each guide item and what it needed
   here (or "not applicable"), and note deprecations left for later.

Update the profile's stack line and **Dependencies** section when a major lands.

## Watch for

- **Failed Dependabot update jobs.** A job that fails opens no PR, so nothing shows in
  the PR list. Security updates skip Dependabot's cooldown but not the package
  manager's minimum release age, so a fresh security fix may fail the job instead of
  opening a PR. Check the repo's Dependabot job logs (Insights → Dependency graph →
  Dependabot) after enabling a release-age rule, and handle a blocked security fix by
  hand.

- **Alerts without PRs (yet).** Security PRs arrive in batches. For a large backlog,
  compare `gh api --paginate 'repos/{owner}/{repo}/dependabot/alerts?state=open&per_page=100'`
  with the open PRs. Cover the gap on a `chore/` branch with a targeted update (named
  packages with their dependencies, never a bare update-everything) and
  `npm audit fix` (never `--force`, which can downgrade). Confirm with the audit
  commands.
- **Several Dependabot PRs at once.** Don't assume they merge cleanly (in one repo,
  three npm PRs all conflicted in the root lockfile). Check each pair at triage:
  `git fetch origin +pull/<a>/head:refs/scratch/pr-<a> +pull/<b>/head:refs/scratch/pr-<b>`,
  then `git merge-tree --write-tree --name-only --no-messages refs/scratch/pr-<a> refs/scratch/pr-<b>`
  (exit 1 and the conflicted paths on a conflict), then `git update-ref -d` both refs.
  - PRs that don't conflict can be verified together: make one scratch worktree `$W`
    as in step 2 (its path written out each time), then for each further PR run
    `git -C "$W" fetch origin pull/<n>/head && git -C "$W" merge --no-edit FETCH_HEAD`
    (always with `-C "$W"`, or the merge lands in your own checkout). If the
    combined run fails, test each PR alone to find the one that broke it.
  - PRs that conflict merge one at a time, in an order you choose up front (security
    updates first, then the grouped minor/patch PR, then single majors): `@dependabot rebase` the next
    one after each merge, and wait for its new head and CI (step 2's **Out of date**).
- **"The dependabot.yml entry that created this PR has been deleted."** After a
  config change, older PRs can't be rebased. Close them, and Dependabot re-creates any
  that are still needed.
- **Formatter or linter bumps that rewrite files.** Merge the version bump on its own,
  then apply the reformat as a separate formatting-only change. Load `kit-dev:work-step` (if it's
  enabled) only to open the `commits.md` at that skill's base directory with Read (not by searching), and follow its formatting-only rules:
  blame-ignore the hash that lands after merge, and exclude files that must stay as
  shipped, such as already-run migrations (for example `notPath`, `.prettierignore`).
- **Lockfile-only churn.** A PR that rewrites most of a lockfile for a few patches
  usually means a lockfile-format or package-manager version change. Compare versions
  before merging.
- **Native optional packages** (rollup, lightningcss, and similar platform binaries).
  If a tooling bump breaks CI with a missing native binding, update those pins in the
  same PR.
- **`@playwright/test` bumps** need `npx playwright install chromium` locally, because
  each version pins its own browser build.
- **Ignore rules** can also suppress security updates. Prefer leaving majors open over
  ignoring them in config.
- **Holding a package back.** Use this when a newer version brings in an advisory, a
  runtime floor, or a toolchain bug.
  - Pin it to an exact version in the manifest (`"pkg": "2.4.6"`, not `^2.4.6`), so a
    routine update can't move it.
  - Dependabot will still propose the newer version. Close that PR or leave it open,
    knowingly.
  - Record the hold in the profile's **Dependencies → Held packages** line: the
    version, the reason, and the exact condition for re-checking it (for example
    "when js-beautify drops glob 13").
  - Note any code workaround the hold or bug forced (a comment at the call site). When
    a bump arrives, test whether the bug is gone, and remove the workaround if it is.
