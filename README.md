# agent-skills-kit

[![CI](https://github.com/rdandrow/agent-skills-kit/actions/workflows/ci.yml/badge.svg)](https://github.com/rdandrow/agent-skills-kit/actions/workflows/ci.yml)

**Shared, versioned workflows for coding agents. A repo opts in with a few lines of
settings and a project profile.**

Reusable [Claude Code](https://claude.com/claude-code) skills for the everyday dev
loop: run the app, fix a bug or build a planned item test-first, check that tests can be
trusted, verify changes in a browser, and keep CI and dependencies healthy.

Without shared workflows, each repo writes its own agent instructions. They drift
apart, a lesson learned in one never reaches the others, and nothing checks that the
instructions still match the tools they describe. The kit splits each skill into two
parts:

- **The workflow lives here**, as a shared, versioned plugin.
- **The facts live in each repo**, in `.claude/project-profile.md`: commands, ports,
  base branch, where the plan lives, and tooling quirks.

That way, one improvement to a workflow reaches every repo, and nothing project-specific
leaks between them.

## Plugins

| Plugin | Skills | Enable when |
|---|---|---|
| `kit-dev` | `project-profile`, `run-locally`, `work-step`, `wrap-up`, `add-package` | Always. It's the base the others build on |
| `kit-testing` | `review-tests`, `playwright-e2e`, `playwright-debug`, `db-integration-tests` | The repo has tests, Playwright e2e tests, or tests against a real database |
| `kit-browser` | `browser-check` | The repo has a UI |
| `kit-ci` | `watch-pr-ci`, `ci-github-actions`, `lighthouse-ci`, `dependency-upgrades`, `quality-gates` | The repo uses GitHub Actions or Dependabot, or adopts or tightens a linter, type checker, or formatter |
| `kit-agents` | `delegate` skill, plus read-only sub-agents `codebase-auditor`, `coverage-assessor`, `docs-researcher` | You want focused audits, coverage mapping, or docs research handed to sub-agents, with the findings verified before use |

Skills and agents are namespaced by plugin (`kit-dev:run-locally`,
`kit-agents:codebase-auditor`), so they never clash with a repo's own.

## Use it in a repo

1. Declare the marketplace and the plugins you want in the repo's committed
   `.claude/settings.json`. Anyone who opens the repo in Claude Code is prompted to
   install them:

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
       "kit-ci@agent-skills-kit": true
     }
   }
   ```

   Enabling a plugin doesn't install it. Accept the install prompt, run `/plugin`, or
   run `claude plugin install <plugin>@agent-skills-kit --scope project` for each one.
   An enabled plugin that isn't installed fails silently (`Unknown skill: ...`).
2. Create the profile by asking Claude to "set up the project profile". The
   `kit-dev:project-profile` skill fills it in from the repo's scripts, configs, CI, and
   any existing local skills.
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

## How the kit learns

1. Work happens in a project. Before each PR (`kit-dev:work-step`) and at the end of
   a session (`kit-dev:wrap-up`), each
   lesson is recorded in one place: the project's profile, its `CLAUDE.md`, personal memory, or
   the project's `.claude/kit-candidates.md` if the lesson would help any repo.
2. In this repo, the `harvest` skill (in `.claude/skills/`) scans the project repos
   across all branches for changes to local skills, profiles, Kit candidates, and
   `CLAUDE.md`. It
   brings the general lessons back into the kit without project names, and opens a PR.
3. After that PR merges, `scripts/harvest-cleanup.sh` writes a patch for each
   project: the harvest's decision on each Kit candidates line (covered, deferred
   until something the harvest named, or declined), IDs for older lines, and any template lines the profile lacks. The
   project applies it with `kit-dev:project-profile` (**Apply a harvest report**).
   Candidates used to be a section of the profile; the same patch moves them into
   `.claude/kit-candidates.md`, once per project. Update the project's `kit-dev` to
   1.0.0 or later before applying that move: an older `wrap-up` puts the section back.

## Updating

Each plugin is versioned separately in its `plugin.json`. A change reaches a repo only
when that plugin's version is bumped. Each plugin's `CHANGELOG.md`
(`plugins/<plugin>/CHANGELOG.md`) says what changed in each version and what a repo
that uses it has to do, if anything: read the entries above your installed version
before updating. `check-installs.sh` (below) prints its path for each plugin that's
behind.

- **Turn on auto-update** for the `agent-skills-kit` marketplace in `/plugin` →
  **Marketplaces**. Third-party marketplaces default to off, and it's a per-person
  setting: Claude Code's docs only document `"autoUpdate": true` in admin-managed
  settings, not in a repo's committed settings. (This repo's own settings carry the
  key only because the `/plugin` toggle wrote it there. Don't copy it as a fix.) With
  it on, new versions should arrive in the background. Open sessions need a restart or `/reload-plugins`.
- **Or update by hand,** from the repo, in this order: refresh the catalog with
  `claude plugin marketplace update agent-skills-kit`, then move this repo's installs
  with `claude plugin update <plugin>@agent-skills-kit --scope project`. The catalog
  refresh alone doesn't change what's installed. Then run the catalog's
  `check-profile.sh` (below): a release can add a profile line.
- **A new plugin** never arrives on its own. Each repo opts in by adding it to
  `enabledPlugins`.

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
plugin's status with the commands that fix it, the changelog to read for each plugin
that's behind, each local skill that has the name of an enabled kit skill, the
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
scripts/install-hooks.sh   # once per clone: the pre-push hook
scripts/check.sh           # before every commit: what CI runs, plus the private-name scan
```

`check.sh` uses jq, ShellCheck, actionlint, and the Claude Code CLI (`npm ci` installs
the version pinned in `package.json`). Locally, a missing tool only warns and skips its
checks (without jq, that's the version-bump and changelog checks and the script tests), but CI requires
all of them, so install them. The private-name scan reads a gitignored `.forbidden-terms`
file at the root of the main clone (linked worktrees share it;
`scripts/scan-terms.sh --terms-path` prints where), one name per line, and fails
closed: create it with at least one name before running the checks.
[CLAUDE.md](CLAUDE.md) has the rules every change follows and the steps before
opening a PR.

## License

MIT
