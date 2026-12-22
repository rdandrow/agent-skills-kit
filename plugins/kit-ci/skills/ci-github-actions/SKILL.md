---
name: ci-github-actions
description: Change, debug, or extend a repo's GitHub Actions CI (workflows, required-check names, SHA-pinned actions, permissions, artifacts, Dependabot config, branch rulesets, reading failed runs with gh). Use before editing anything in .github/, when a CI check fails or is flaky, when adding a test command that CI should run, or when setting up branch rules.
---

Read **CI** and **Test** in `.claude/project-profile.md` for this repo's workflow files, job and
check names, artifacts, and known CI-only behavior (**CI → CI quirks**), plus **Run** and **Dependencies**
when a job uses service containers, and **Branching** for a ruleset. If the CI facts aren't recorded, read
`.github/workflows/*` and add them to the profile. If the profile is missing, or a
line you need from another section is, use `kit-dev:project-profile` (if it's enabled)
or ask the user. Don't guess.

Treat workflow changes like code: keep them small, get them reviewed, and prove they
can fail.

## Conventions (keep these when editing)

- **Job `name:` is the required-check name** (a matrix or reusable job's differs: the ruleset section). Renaming a job silently drops it from
  branch rules, and the PR then waits forever for a check that never reports. Rename
  only together with the ruleset, and update the profile and README.
- **Pin every action to a full commit SHA**, with the release as a comment:
  `uses: actions/checkout@<40-char sha> # v5.0.0`. Tags can move; SHAs can't.
  Dependabot bumps both. To pin by hand:
  `gh api repos/<owner>/<action>/releases/latest -q .tag_name`, then
  `gh api repos/<owner>/<action>/commits/<tag> -q .sha`. Use official (`actions/*`) or
  well-maintained actions, and prefer a plain `run:` step over an action that just
  wraps a script.
- **Pin service containers too** (`services:` images such as `postgres:18.7`), by tag
  plus digest (`image: postgres:18.7@sha256:<digest>`), and keep the major in line with
  production and the profile's **Run → Services** line. Dependabot's `github-actions`
  updates cover `uses:` lines, so check whether anything in the repo bumps these
  images. If nothing does, record the pin under the profile's
  **Dependencies → Held packages** with when to re-check it.
- **Pin a base image the repo builds from** (a Dockerfile's `FROM`) the same way, tag
  plus digest, and add a Dependabot entry with `package-ecosystem: "docker"` and the
  `directory` holding that Dockerfile, one per directory: it updates the tag and
  digest of `FROM` lines in a Dockerfile or Containerfile (dependabot-core's source).
  A digest pin nothing updates goes stale without a sign.
- **Least privilege:** set top-level `permissions: contents: read` and
  `persist-credentials: false` on checkout. Grant more per job, only where a step needs
  it. Never use `pull_request_target` to reach secrets.
- **Runtime version from the repo** (`node-version-file: .nvmrc`,
  `python-version-file`, ...), never hardcoded.
- **CI runs the repo's scripts, not inline commands**, so `npm run <x>` (or the
  equivalent) locally is exactly what CI ran. A new suite gets a script first, then a
  step.
- **One pre-push script for every gate** (for example `verify`): it runs each gate
  even after one fails, prints a summary of all of them, and is what CI runs too. Then
  "before pushing" is one command, and local and CI can't drift: in one repo, gates
  kept as separate manual steps were skipped, and CI failed on the one nobody ran. The
  profile's **Test → Baseline (all gates)** line names that script. Prove it by
  breaking every gate at once and checking the summary lists them all.
- **Secret scanning over history needs the history:** `actions/checkout` fetches one
  commit by default, so a history scan (gitleaks and similar) checks only that commit.
  Set `fetch-depth: 0` on that job. If a local pre-commit hook does the same scan and
  is installed by a `prepare` script, check it in a fresh worktree: some package
  managers skip `prepare` when the install has nothing to do. Prove both layers with a
  randomly generated fake token in a **throwaway worktree**, never on the branch:
  commit it there (the hook should block it; then `--no-verify`), and run the CI job's
  scan command locally against that worktree's history. Don't push a token-shaped
  string to prove the CI side: it lands in remote history and can trigger push
  protection or secret-scanning alerts.
- **Artifacts:** upload with `if: ${{ !cancelled() }}` so failures keep their reports.
  Also set `retention-days`, `if-no-files-found: ignore`, and
  `include-hidden-files: true` for dot-directories.
- **Concurrency:** a newer push cancels the superseded run on PR branches. Runs on the
  default branch always finish.
- **`timeout-minutes` on every job**, so a hung server can't burn the minutes quota.
  Check plan minutes before adding browsers or matrix entries.
- **Playwright:** `npx playwright install --with-deps chromium` on every run.
  Restoring a browser cache takes about as long as downloading, and OS deps can't be
  cached.
- Write human-readable results (coverage, scores) to `$GITHUB_STEP_SUMMARY` from a
  small, unit-tested script, not inline shell. A failed run is when the summary is
  read, so give its step `if: ${{ !cancelled() }}`, have it say so when the report
  file is missing, and check that the tool writes its report when a test fails
  (Vitest's coverage doesn't unless `coverage.reportOnFailure` is on).

## Guard files that must never be tracked

When a repo keeps private material next to its code (handoff documents, exported PDFs,
personal notes), `.gitignore` alone isn't enough: `git add -f`, or a file committed
before the rule existed, gets past it. Back the ignore rule with a CI step that fails if
any such file is tracked:

```yaml
- name: No private documents tracked
  run: |
    files=$(git ls-files -- ':(icase)*.pdf' 'docs/private/*') || exit 1
    files=$(printf '%s\n' "$files" | grep -vxF 'public/allowed.pdf') || [ $? -eq 1 ]
    if [ -n "$files" ]; then echo "Tracked private files:"; echo "$files"; exit 1; fi
```

- In a plain pathspec (no `:(glob)` magic), `*` also matches `/`, so `'*.pdf'` catches
  `docs/a/b.pdf` and `'docs/private/*'` catches files in subfolders. `:(icase)` catches
  `.PDF`. Mirror every pathspec in `.gitignore`, so a plain `git add .` never stages
  them: `*.[pP][dD][fF]`, `/docs/private/`, and `!/public/allowed.pdf` for the
  allowlist.
- `|| exit 1` keeps a failing `git ls-files` from passing as "nothing found", and
  `|| [ $? -eq 1 ]` does the same for `grep`: 1 means no lines left (clean), 2 is an
  error. Both forms survive the `bash -e -o pipefail` that GitHub runs steps with.
- Allowlist intended files exactly (`grep -vxF`), never with a pattern.
- Prove it fails: commit a dummy file on a `TEMP:` commit, or run the step locally
  after `git add -f`.

## CI-only behavior in configs

Test configs usually key off `process.env.CI`: `forbidOnly`, retries, CI reporters.
Server reuse is not a CI-only setting: keep Playwright's `reuseExistingServer: false`
everywhere, or a leftover local server gets tested instead of the fresh build. A test that only passes on retry is a bug, so treat "flaky" in the report
as a failure to fix (Playwright's `failOnFlakyTests` makes the run fail on one:
`kit-testing:playwright-e2e`, if it's enabled). `GITHUB_ACTIONS` is set only on GitHub runners. Use it, not `CI`,
for runner-specific workarounds such as Chrome's `--no-sandbox`, so `CI=1` locally
stays faithful.

**A test that needs a daemon or a heavy tool** (a container engine, a browser) may
skip when it's missing, but only off CI. Where the runner is known to have the tool,
a missing tool fails the test: key on `CI` and the platform (unlike a runner-only
workaround, `CI=1` on a laptop should fail the same way). Otherwise CI passes by
skipping it. In one repo the image build test skips on a laptop and on the macOS
runner, and fails without Docker on the Linux one. The skip's message says which tool
is missing. A local run is read the same way:
a skipped test or a "not installed" warning is not a pass, so look for them in the
output before calling the gates green.

## Reproduce a CI failure locally

```sh
nvm use && npm ci            # or the profile's equivalent: same runtime, same lockfile
CI=1 <failing script>
```

If it passes locally but fails in CI, suspect:

- **Timing:** CI runners are slower. Look for races, not timeouts to raise, and time
  the app's own path before blaming the runner (`kit-testing:playwright-debug` step 4,
  if it's enabled).
- **Fonts:** Linux renders fonts differently, which causes layout and overflow
  differences.
- **Timezone and locale:** pin `TZ` where tests depend on dates. A literal for text
  the code formats in the reader's locale passes only under the locale it was written
  in (load `kit-testing:review-tests`, if it's enabled, only to open
  `quick-checklist.md` at that skill's base directory with Read, not by searching).
- **Case-sensitive paths:** macOS is case-insensitive and Linux isn't, so
  `import './Foo'` for `foo.ts` breaks only in CI.
- **Generated code that's gitignored.** Locally a dev server or build plugin has
  already generated it, but a fresh CI checkout hasn't, so the type-check fails there
  first. Give the generation **one script** (for example `npm run generate`) that both
  the local build config and the CI step call, so the options live in one place and an
  options change can't make CI type-check different code. Run it in CI before the
  type-check. The profile's **Test → Generated code** line names that script.

**Image builds that fail with `429` off CI:** Docker Hub limits pulls with no sign-in
to 100 per IP address in six hours, and 200 for a free account (Docker's docs). A
long run of local image builds (one repo's batch of mutations made about 40) ends in
"You have reached your pull rate limit"; `docker login` raises it. GitHub-hosted
runners aren't limited for public images; self-hosted ones are (GitHub's Actions
limits page).

## Read a failed run

```sh
gh pr checks <n>            # a snapshot; to wait for a run, see kit-ci's watch-pr-ci
gh run list --workflow <file>.yml --branch "$(git branch --show-current)" --limit 5
gh run view <run-id> --log-failed   # nothing for a job cancelled in the queue: watch-pr-ci step 2
gh run download <run-id> -n <artifact> -D "$SCRATCH/<artifact>"
gh run rerun <run-id> --failed       # only after diagnosing, never to "fix" flakes; when to ask first: watch-pr-ci step 5
gh workflow run <file>.yml           # trigger a scheduled or manual workflow by hand; ask the user first
# $SCRATCH: this session's scratchpad directory, or a `mktemp -d` if there isn't one
# (a variable doesn't outlive one command: write its path into each). Never empty.
```

**Color codes in logs:** `gh run view --log` can print them as literal text (`^[[2m`,
the characters `^`, `[`, `[`), not escape bytes. Then the usual
`sed 's/\x1b\[[0-9;]*m//g'` strips nothing, and a grep for a pass count silently
matches nothing. Strip both forms
(`sed -e 's/\x1b\[[0-9;]*m//g' -e 's/\^\[\[[0-9;]*m//g'`), or check with `od -c` first.

## Changing CI

1. Edit workflows on a branch, never on the default branch.
2. Prove a new or changed gate can fail: push a deliberately broken `TEMP:` commit
   (with push approval) or run the broken command locally with `CI=1`, see it go red,
   then revert. Note it in the PR's test plan (for an open PR, start from its current
   body: `gh pr view <n> --json body -q .body`; never post a fresh one). **Tools can fail silently:** one code
   generator printed `Error: ENOENT` and exited 0, so a gate that trusted the exit code
   always passed. Grepping for known error text wasn't enough either (a thrown
   `TypeError` also exited 0). Require the tool's **success** output and treat
   anything else as a failure, and test the gate with each way it can go wrong.
3. Run `actionlint` before pushing if it's installed. Otherwise GitHub validates only
   on push, and a YAML or expression error shows up as a run that fails instantly with
   "Invalid workflow file". Check `gh run list` right after pushing.
4. Update the profile's **CI** section and the README when jobs, checks, or artifacts
   change.

## Required checks (rulesets)

This changes repo settings, so **only do it with the user's explicit approval.** Branch
protection on private repos may need a paid plan (the API returns 403). Check the
current rulesets API docs first, since the fields change.

**Read the check names and the app from a commit, don't type them.** A name that
differs by one character leaves every PR waiting for a check that never reports:

```sh
gh api --paginate 'repos/{owner}/{repo}/commits/<ref>/check-runs?per_page=100' -q '.check_runs[] | "\(.name) | \(.app.id) \(.app.slug)"'
```

`<ref>` is a PR's head (`gh pr view <n> --json headRefOid -q .headRefOid`), since a
PR is where the ruleset waits for the check: the newest PR whose checks ran after the
last change to the workflows, or the default branch when there is none (it lacks a
check that runs only on `pull_request`, and lists ones that run only on a push, which
no PR reports: never require those). Then check each name comes from a job the default
branch's workflow still defines (an older run or an unmerged PR can carry one since
renamed), and keep it as read: a matrix job reports `<name> (<values>)`, or its `name:` filled in
when that uses a matrix value; a job with no `name:`, its id; a reusable workflow's, `<caller> / <job>`.

Each required check gets that name as `context` and that app's id as `integration_id`
(GitHub Actions' was 15368 on github.com in December 2026; read it, since another
host's differs), so a status of the same name from anything else doesn't satisfy it.
Set `allowed_merge_methods` to the methods the repo merges with (**Branching → Merge
method**), and record each name as read in **CI → Required checks**. When the owner's other
repos have a ruleset, read one (`gh api 'repos/{owner}/<other repo>/rulesets'`, then
`…/rulesets/<id>`) and match it, so the repos stay alike.

```sh
gh api -X POST 'repos/{owner}/{repo}/rulesets' --input - <<'JSON'
{
  "name": "default branch: require CI",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 0, "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false, "require_last_push_approval": false,
        "required_review_thread_resolution": false,
        "allowed_merge_methods": ["<merge, squash, rebase: the ones the repo uses>"] } },
    { "type": "required_status_checks", "parameters": {
        "strict_required_status_checks_policy": true,
        "required_status_checks": [
          { "context": "<check name, as read above>", "integration_id": <app id, as read above> } ] } }
  ]
}
JSON
```

Never require non-blocking-by-design checks, such as scheduled external-link checks.
