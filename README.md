# agent-skills-kit

[![CI](https://github.com/rdandrow/agent-skills-kit/actions/workflows/ci.yml/badge.svg)](https://github.com/rdandrow/agent-skills-kit/actions/workflows/ci.yml)

**Shared, versioned workflows and engineering guidance for coding agents. A repo opts
in with a few lines of settings and a project profile.**

Reusable [Claude Code](https://claude.com/claude-code) skills for the everyday dev
loop: run the app, fix a bug or build a planned item test-first, check that tests can be
trusted, verify changes in a browser, and keep CI and dependencies healthy. Some skills
also carry guidance on how the code itself is built: how an API reports its errors,
what a health check should test, who may call an endpoint, and how a switch meant only
for tests stays off in production.

Without shared skills, each repo writes its own agent instructions. They drift
apart, a lesson learned in one never reaches the others, and nothing checks that the
instructions still match the tools they describe. The kit splits each skill into two
parts:

- **The workflow or guidance lives here**, as a shared, versioned plugin.
- **The facts live in each repo**, in `.claude/project-profile.md`: commands, ports,
  base branch, where the plan lives, and tooling quirks.

That way, one improvement to a skill reaches every repo, and nothing project-specific
leaks between them. What one application framework does (how it routes, when an auth
library runs its hooks) stays in the repo that uses it.

## Plugins

| Plugin | Skills | Enable when |
|---|---|---|
| `kit-dev` | `project-profile`, `run-locally`, `work-step`, `wrap-up`, `add-package`, `audit-pr` | Always. It's the base the others build on |
| `kit-testing` | `review-tests`, `playwright-e2e`, `playwright-debug`, `db-integration-tests` | The repo has tests, Playwright e2e tests, or tests against a real database |
| `kit-browser` | `browser-check` | The repo has a UI |
| `kit-ci` | `watch-pr-ci`, `ci-github-actions`, `lighthouse-ci`, `dependency-upgrades`, `quality-gates` | The repo uses GitHub Actions or Dependabot, or adopts or tightens a linter, type checker, or formatter |
| `kit-agents` | `delegate` skill, plus read-only sub-agents `codebase-auditor`, `coverage-assessor`, `docs-researcher` | You want focused audits, coverage mapping, or docs research handed to sub-agents, with the findings verified before use |

What each skill does (its `SKILL.md` description says when Claude loads it):

- **`kit-dev`:** `project-profile` writes the repo's profile and checks the installs;
  `run-locally` starts the app, confirms it's serving, and stops what it started;
  `work-step` takes a bug, a feature, or a planned item from branch to PR; `wrap-up`
  ends a session and records its lessons; `add-package` adds a package to a JavaScript
  or TypeScript monorepo; `audit-pr` checks a PR another session or person wrote.
- **`kit-testing`:** `review-tests` checks that a branch's tests can fail;
  `playwright-e2e` has the conventions for writing e2e tests; `playwright-debug`
  finds why one fails or is flaky; `db-integration-tests` runs tests against a real
  database.
- **`kit-browser`:** `browser-check` looks at a change in the running app.
- **`kit-ci`:** `watch-pr-ci` follows a PR's checks and acts on a failure;
  `ci-github-actions` changes or debugs workflows; `lighthouse-ci` handles score
  budgets; `dependency-upgrades` handles Dependabot PRs and audit findings;
  `quality-gates` adopts or tightens a code checker.
- **`kit-agents`:** `delegate` hands a read-only task to a sub-agent and verifies what
  it reports.

Guidance sits inside these skills, in a section or in a file next to the skill that
the skill opens when the work needs it. For example, `work-step`'s
[`server-boundaries.md`](plugins/kit-dev/skills/work-step/server-boundaries.md)
covers an API's errors, configuration read from the database, pooled connections,
health checks, who may call an endpoint, and switches meant only for tests.

Skills and agents are namespaced by plugin (`kit-dev:run-locally`,
`kit-agents:codebase-auditor`), so their names never clash with a repo's own. A local
skill that does the same job still loads alongside the kit's, though, even when it has
the same name: `check-installs.sh` (below) lists each local skill named like a skill
in an enabled kit plugin. Once the repo facts it holds are in the profile, delete it,
or rename it if it holds a workflow only that repo has.

## Requirements

- **macOS or Linux.** The shipped scripts are bash and are tested on both, including
  macOS's bash 3.2 and BSD tools. Windows is untested: use WSL.
- **Claude Code**, with plugin support (`claude plugin`).
- **A repo on GitHub**, with **git** and the **GitHub CLI** (`gh`), signed in:
  `work-step` lists and opens PRs with it, and other skills watch CI and read
  Dependabot PRs. The skills name no other host's tools, so another host is untested.
- **`python3`** for `kit-dev`'s `check-installs.sh`.

What each plugin needs beyond that:

| Plugin | Needs |
|---|---|
| `kit-dev` | `lsof` and `curl` for `run-locally` (find what's listening, wait for the app to answer). `jq` for `audit-pr` (it reads a PR's earlier audit reports) and to check a Homebrew service |
| `kit-testing` | The repo's own test runner: Playwright for the Playwright skills, a database it can start for `db-integration-tests`. `lsof` and `curl` for `playwright-debug` (an old server still answering, the HTML a page serves). `perl` for `review-tests`' `mutate.sh`, which uses it to time-limit each mutation (without it the run has no limit, and says so; a `MUTATE_TIMEOUT` above 0 is refused) |
| `kit-browser` | Playwright in the repo, or browser MCP tools (with neither, it says it did no visual check). `gh` to publish screenshots for a PR: by default they go to a secret gist on your account, which is unlisted, not private (anyone with the link can open it), and the profile's **PR screenshots** line can name another method. macOS `sips`, if present, turns PNGs into smaller JPEGs first. `curl` on the path with no browser tools |
| `kit-ci` | `gh` for the GitHub Actions and Dependabot skills. The repo's Lighthouse CI setup for `lighthouse-ci` |
| `kit-agents` | Nothing more |

## Use it in a repo

1. Declare the marketplace and the plugins you want in the repo's committed
   `.claude/settings.json`:

   ```json
   {
     "extraKnownMarketplaces": {
       "agent-skills-kit": {
         "source": { "source": "github", "repo": "rdandrow/agent-skills-kit" }
       }
     },
     "enabledPlugins": {
       "kit-dev@agent-skills-kit": true,
       "kit-testing@agent-skills-kit": true,
       "kit-browser@agent-skills-kit": true,
       "kit-ci@agent-skills-kit": true,
       "kit-agents@agent-skills-kit": true
     }
   }
   ```

   This enables all five: leave out the ones the **Plugins** table says you don't
   need. Then install them, in one of two ways:

   - **In Claude Code:** open the repo and trust the folder. On Claude Code 2.1.332,
     a first trust of the folder added the marketplace and fetched the enabled
     plugins with no prompt, and their skills loaded (a folder trusted before the
     settings were added wasn't tried: if a kit skill is `Unknown skill` there, use
     the shell path). It records no install for the repo, though:
     `check-installs.sh` (below) then lists them as `MISSING`. Its install commands
     record each one at project scope, so the check can follow its updates. Step 2's
     skill runs that check and those installs for you, and puts back a settings file
     they only reordered.
   - **From a shell,** in the repo's root (a project-scope install is recorded for the
     directory it runs in): add the marketplace first, then install each plugin:

     ```sh
     claude plugin marketplace add rdandrow/agent-skills-kit
     claude plugin install kit-dev@agent-skills-kit --scope project   # and once for each other plugin you enabled
     ```

     On 2.1.332, with a fresh Claude Code configuration, every install failed with
     "not found in marketplace" until the first line had run.

     Then start a new session, or run `/reload-plugins` in one that's already open.

   `claude plugin install` rewrites `.claude/settings.json` in its own key order, and
   may rewrite `settings.local.json` too, if the repo has one (on 2.1.332,
   project-scope installs left that one alone). Copy them first, and put them back if only the order changed
   (`jq -S .` prints the same for both copies), so a
   committed file doesn't churn. An enabled plugin that isn't installed or fetched fails
   silently (`Unknown skill: ...`).
   Anyone who opens the repo later (a teammate, a second machine) has the settings
   and the profile already: they ask Claude to "check the kit installs", or run the
   shell path, once.
2. Create the profile by asking Claude to "set up the project profile". The
   `kit-dev:project-profile` skill fills it in from the repo's scripts, configs, CI, and
   any existing local skills. It also checks the installs, and offers four things you
   can decline: the `permissions.ask` rules (Claude Code then asks before the usual
   commands that push, change a PR, or run a workflow), the listing setting below, a
   `CLAUDE.md` line that sends every change to how the app behaves through
   `kit-dev:work-step`, however small (without it, a small change is often made with
   no skill loaded), and `permissions.allow` rules for the profile's own test
   commands, so a session doesn't stop to ask before each gate run. Commit the
   profile and the settings, so everyone who opens the repo has them.
3. Delete local skills the kit now covers, once the repo facts they hold are in the
   profile (`check-installs.sh`, below, lists each one that has a kit skill's name).
   Keep the ones that are truly project-only,
   such as a conventions skill or a content-authoring skill, and point to them from the
   profile's **Conventions skill** line.

**On a model with a 200k-token context window,** also set this in the same
`.claude/settings.json`:

```json
"skillListingBudgetFraction": 0.03
```

Claude Code gives its list of skills 1% of the context window. At 200k its built-in
skills fill that: in the three repos checked, every kit skill was listed by name only,
with nothing to say when to use it. At 3% (about 4k more tokens a session) all of them
kept their descriptions, and on a 1M-token window they did without it. Check yours with
`/context`: a kit skill shown as "< 20" tokens has lost its description, and a higher
fraction brings it back. You can always run one by name.

To install for yourself only (every repo), use
`/plugin marketplace add rdandrow/agent-skills-kit` and then
`/plugin install kit-dev@agent-skills-kit`.

## Principles

1. **Enforce what you can instead of only writing it down.** The mechanical parts of
   the profile contract, the version-bump rule, and the scan for private names are
   checks and hooks, not sentences in a skill.
2. **Every guardrail traces back to a real failure**, such as never
   `git checkout -- <file>` to undo a test mutation, and pushing only with approval.
3. **Instructions are checked against the tool, not just reviewed.** Each command and
   flag a skill recommends is checked against the tool's own help, docs, or source, or
   marked "unverified" in the skill text, and changes to what a skill does get a trial
   run before they ship.
4. **Everything comes from real work, and a section comes before a new skill.** A
   workflow or a piece of guidance enters the kit only after an incident, a local
   skill in use, or a request made during real work. It goes into an existing skill
   when one fits: every skill's description takes a share of the skill listing in
   every session of every repo that enables its plugin, and a full listing drops
   descriptions (see the 200k note above). So each plugin has a description budget
   that `scripts/check.sh` holds it to.

## How the kit learns

1. Work happens in a project. Before each PR (`kit-dev:work-step`) and at the end of
   a session (`kit-dev:wrap-up`), each
   lesson is recorded in one place: the project's profile, its `CLAUDE.md`, personal memory, or
   the project's `.claude/kit-candidates.md` if the lesson would help any repo. A
   procedure that would work elsewhere with different facts (a debugging routine, a
   test matrix) becomes a local skill in the project, with a candidate line pointing
   to it.
2. In this repo, the `harvest` skill (in `.claude/skills/`) scans the project repos
   across all branches for changes to local skills, profiles, Kit candidates, and
   `CLAUDE.md`, and sorts each one. A lesson for one project, or about one
   application framework, stays there. A lesson that fits an existing kit skill
   becomes a section of it, or a file next to it. Only a candidate no kit skill can
   hold goes through the **promotion gate**
   ([`promotion-gate.md`](.claude/skills/harvest/promotion-gate.md)): where it came
   from, whether it's in scope, the profile lines it would read, why it isn't a
   section of a skill that exists, and which descriptions in its plugin get shorter
   to pay for its own (or, if the user agrees, how far the plugin's budget rises).
   The user decides on that proposal. Once they agree, the skill gets a trial run on
   a different stack and an eval that checks a plain request loads it. One project's
   evidence is enough: the trial stands in for waiting until a second project asks.
   A new skill gets its own PR.
3. The harvest brings what it takes back into the kit without project names, and
   opens a PR. Every candidate leaves with a decision: covered (taken into the kit),
   declined, or deferred until something named happens, with a date to look again.
   After that PR merges, `scripts/harvest-cleanup.sh` writes a patch for each
   project: that decision on each Kit candidates line, IDs for older lines, and any
   template lines the profile lacks. The
   project applies it with `kit-dev:project-profile` (**Apply a harvest report**).
   Candidates used to be a section of the profile; the same patch moves them into
   `.claude/kit-candidates.md`, once per project. Update the project's `kit-dev` to
   1.0.0 or later before applying that move: an older `wrap-up` puts the section back.

## Updating

Each plugin is versioned separately in its `plugin.json`. A change reaches a repo only
when that plugin's version is bumped. Each plugin's `CHANGELOG.md`
(`plugins/<plugin>/CHANGELOG.md`) says what changed in each version and what a repo
that uses it has to do, if anything: read the entries above your installed version
before updating. `check-installs.sh` (below) prints those entries, and the file's
path, for each plugin that's behind.

- **Turn on auto-update** for the `agent-skills-kit` marketplace in `/plugin` →
  **Marketplaces**. Third-party marketplaces default to off, and it's a per-person
  setting: Claude Code's docs only document `"autoUpdate": true` in admin-managed
  settings, not in a repo's committed settings. (This repo's own settings carry the
  key only because the `/plugin` toggle wrote it there. Don't copy it as a fix.) With
  it on, new versions should arrive in the background. Open sessions need a restart or `/reload-plugins`.
- **Or update by hand,** from the repo, in this order: refresh the catalog with
  `claude plugin marketplace update agent-skills-kit`, then move this repo's installs
  with `claude plugin update <plugin>@agent-skills-kit --scope project` (`--scope user`
  for one you installed for yourself; `check-installs.sh`, below, prints the right one). The catalog
  refresh alone doesn't change what's installed. Then run the catalog's
  `check-profile.sh` (below): a release can add a profile line.
- **A new plugin** never arrives on its own. Each repo opts in by adding it to
  `enabledPlugins`.

### Compatibility

Every plugin is at 1.0.0 or later, and its version says what an update can change
for a repo that uses it:

- **Within a major version, these stay:** the plugin's name and the marketplace's;
  the names of its skills and agents; the profile's headings and lines
  (`template.md`); its shipped scripts and their flags; what a script's existing
  flags, statuses, and exit codes mean; the script output a caller reads; and what an
  existing Kit candidates line and status mean.
- **A minor version adds** a skill, an agent, a profile line, or a script, may
  give a skill or agent a new step, or have it ask for or return something it didn't
  (a go-ahead, a line in a PR body, a part of its report), and may
  change a script's flags, exit codes, or the output a caller reads by adding to
  them (a new flag, status, or exit code). It may also add a form of Kit candidates
  line, or reword what a candidate status means, when existing lines and the
  scripts that read them are unaffected. `check-profile.sh` (below) lists a profile
  line a release added.
- **A patch** changes wording, lessons, and fixes that don't change what a skill or
  script asks for or returns. A lesson that only sharpens a step a skill already has
  is one.
- **A major version** may rename or remove the plugin, a skill, an agent, or a
  profile heading or line, remove a script or flag, remove or change script output a caller
  reads, or change what an existing
  flag, status, exit code, or candidate line or status means. A renamed marketplace
  is a major version of every plugin. Its changelog entry says **Breaking** and
  gives the steps.

Not promised: a skill's wording and its step numbers, and this repo's own scripts,
checks, and plans, which ship to no one. These are the levels the maintainer
releases by (`CLAUDE.md`, **Releasing**), restated for a repo that uses the kit.

### Check that a repo is actually up to date

Don't assume auto-update ran. In practice, repos have stayed several releases behind
with the per-person `/plugin` toggle on, and a repo can have plugins enabled that were
never installed for it. Ask Claude to "check the kit plugins are installed and up to
date" (the `kit-dev:project-profile` skill runs the check), or run it yourself from
anywhere in the repo. Refresh the catalog first: the script ships in it, so an old
catalog may not have it yet.

```sh
claude plugin marketplace update agent-skills-kit
bash "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/marketplaces/agent-skills-kit/plugins/kit-dev/skills/project-profile/check-installs.sh"
```

Next to it is `check-profile.sh`, which lists each heading or line the profile
template has and this repo's profile lacks: run it after an update, since a release
can add a profile line.

`check-installs.sh` reads `enabledPlugins` and `permissions` (user, project, and local settings), the installs recorded
for this repo's path (or for you at user scope), and the catalog, then prints each
plugin's status with the commands that fix it, the changelog entries above the
installed version (and the file's path) for each plugin that's behind, each local skill that has the name of an enabled kit skill, the
`permissions.ask` rules this repo lacks (with them, Claude Code asks before the usual
commands that push, change a PR, or run a workflow), and the profile check to run next. It doesn't install anything. The only
thing it changes is the cached catalog, which it refreshes first (skip that with
`--offline`, and its `ok` then reads `ok (cache)`). Two traps it works around:

- `claude plugin update` can report "already at the latest version" for a plugin that
  isn't installed in this project at all. Install those instead.
- `claude plugin list` shows project-scope installs from every project, so it can't
  tell you about this one.

## Developing the kit

```sh
scripts/install-hooks.sh   # once per clone: the pre-commit and pre-push hooks
scripts/check.sh           # before a push: what CI runs, plus the private-name scan
scripts/check.sh --fast    # the same without the script tests, in seconds (the pre-commit hook runs it)
scripts/test-plan-draft.sh # a PR's test plan, the parts that come from saved logs (--check, --prove, --evals, --reviews)
scripts/audit-claims.sh <pr> # after CI: the checks an audit starts with (CI, names, eval stamps, commits), on your own PR
scripts/run-evals.sh <plugin> # before releasing a plugin: real model sessions, billed to you (CLAUDE.md, Releasing)
scripts/review-stamp.sh    # record each /code-review round (--record <level> <range>); --list shows the commits no round read
```

`check.sh` uses jq, ShellCheck, actionlint, and the Claude Code CLI (`npm ci` installs
the version pinned in `package.json`). Locally, a missing tool only warns and skips its
checks (without jq, that's the version-bump, changelog, and manifest checks and the script tests), but CI requires
all of them, so install them. The private-name scan reads a gitignored `.forbidden-terms`
file at the root of the main clone (linked worktrees share it;
`scripts/scan-terms.sh --terms-path` prints where), one name per line, and fails
closed: create it with at least one name before running the checks.
[CLAUDE.md](CLAUDE.md) has the rules every change follows and the steps before
opening a PR.

## Security

Report a vulnerability privately, through the repo's **Security** tab ("Report a
vulnerability"): `SECURITY.md` says what's in scope.

## License

MIT
