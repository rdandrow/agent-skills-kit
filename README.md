# agent-skills-kit

[![CI](https://github.com/rdandrow/agent-skills-kit/actions/workflows/ci.yml/badge.svg)](https://github.com/rdandrow/agent-skills-kit/actions/workflows/ci.yml)

Reusable [Claude Code](https://claude.com/claude-code) skills for the everyday dev
loop: run the app, execute a planned work item test-first, check that tests can be
trusted, verify changes in a browser, and keep CI and dependencies healthy.

The kit splits each skill into two parts:

- **The workflow lives here**, as a shared, versioned plugin.
- **The facts live in each repo**, in `.claude/project-profile.md`: commands, ports,
  base branch, where the plan lives, and tooling quirks.

That way, one improvement to a workflow reaches every repo, and nothing project-specific
leaks between them.

## Plugins

| Plugin | Skills | Enable when |
|---|---|---|
| `kit-dev` | `project-profile`, `run-locally`, `work-step`, `wrap-up` | Always. It's the base the others build on |
| `kit-testing` | `review-tests`, `playwright-e2e`, `playwright-debug`, `db-integration-tests` | The repo has tests, Playwright e2e tests, or tests against a real database |
| `kit-browser` | `browser-check` | The repo has a UI |
| `kit-ci` | `watch-pr-ci`, `ci-github-actions`, `lighthouse-ci`, `dependency-upgrades` | The repo uses GitHub Actions or Dependabot |

Skills are namespaced by plugin (`kit-dev:run-locally`), so they never clash with a
repo's own local skills.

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
3. Delete local skills the kit now covers. Keep the ones that are truly project-only,
   such as a conventions skill or a content-authoring skill, and point to them from the
   profile's **Conventions skill** line.

To install for yourself only (every repo), use
`/plugin marketplace add rdandrow/agent-skills-kit` and then
`/plugin install kit-dev@agent-skills-kit`.

## How the kit learns

1. Work happens in a project. At the end of a session, `kit-dev:wrap-up` records each
   lesson in one place: the project's profile, its `CLAUDE.md`, personal memory, or
   the profile's **Kit candidates** section if the lesson would help any repo.
2. In this repo, the `harvest` skill (in `.claude/skills/`) scans the project repos
   across all branches for changes to local skills, profiles, and `CLAUDE.md`. It
   brings the general lessons back into the kit without project names, and opens a PR.

## Updating

Each plugin is versioned separately in its `plugin.json`. A change reaches a repo only
when that plugin's version is bumped.

- **Turn on auto-update** for the `agent-skills-kit` marketplace in `/plugin` →
  **Marketplaces**. Third-party marketplaces default to off, and it's a per-person
  setting: Claude Code's docs only document `"autoUpdate": true` in admin-managed
  settings, not in a repo's committed settings. With it on, new versions arrive in
  the background. Open sessions need a restart or `/reload-plugins`.
- **Or update by hand.** `/plugin marketplace update agent-skills-kit` only refreshes
  the catalog. The plugins installed for a repo move when you run, from that repo:

  ```sh
  claude plugin update <plugin>@agent-skills-kit --scope project
  ```

- **A new plugin** never arrives on its own. Each repo opts in by adding it to
  `enabledPlugins`.

### Check that a repo is actually up to date

Don't assume auto-update ran. In practice, repos have stayed several releases behind
with the toggle on, and a repo can have plugins enabled that were never installed for
it. Kit plugins are installed per project, so check per project, from the repo's root
directory (the path must match exactly):

```sh
python3 -c "import json,os,sys; d=json.load(open(os.path.expanduser('~/.claude/plugins/installed_plugins.json')))['plugins']; [print(k, e['version']) for k,v in d.items() if k.endswith('@agent-skills-kit') for e in v if e.get('projectPath')==sys.argv[1]]" "$PWD"
```

Compare the versions with each plugin's `plugin.json` on `main`. Then:

- **Behind:** run `claude plugin update` (above) for each plugin, then `/reload-plugins`.
- **Missing** (an enabled plugin with no line): run
  `claude plugin install <plugin>@agent-skills-kit --scope project`. Don't trust
  `claude plugin update` here: for a plugin that isn't installed in this project it
  can report "already at the latest version". `claude plugin list` doesn't help
  either, because it shows project-scope installs from every project.

Installing can reorder the repo's `.claude/settings.json`. If the content is unchanged,
put the original back (copy it before installing).

## Contributing / developing

See [CLAUDE.md](CLAUDE.md) for the rules kit skills follow. Run `scripts/check.sh`
before committing.

## License

MIT
