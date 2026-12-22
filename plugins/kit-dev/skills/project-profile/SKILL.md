---
name: project-profile
description: Create, fill in, or update this repo's .claude/project-profile.md, the file of project facts every agent-skills-kit skill reads, and check that the kit plugins are installed and current. Use when a kit skill reports the profile is missing or has a gap, when setting up the kit in a new repo, when kit skills are missing ("Unknown skill") or may be out of date, after the project's commands, ports, or conventions change, or to apply a kit harvest's report ("apply the harvest report", "mark the kit candidates covered").
---

A kit skill holds a workflow, or guidance for a kind of work;
`.claude/project-profile.md` holds the facts it needs for this repo. Skills read it instead of guessing, so a wrong profile
means wrong commands everywhere. Fill it in from evidence, not assumptions.

## Create

1. If `.claude/project-profile.md` exists, go to **Update** instead.
2. Copy `template.md` (at `<this skill's base directory>/template.md`, not in the repo,
   like every script and template named below) to `.claude/project-profile.md`.
3. Fill each section from the repo itself:
   - `package.json` / `composer.json` / `Makefile` / `pyproject.toml` scripts
   - framework config (`vite.config.*`, `astro.config.*`, `playwright.config.*`, `phpunit.xml`, ...)
   - checker config and baselines (`eslint.config.*`, `eslint-suppressions.json`,
     `tsconfig*.json`, `phpstan.neon`, `phpstan-baseline.neon`, `mypy.ini`, `pyproject.toml`)
   - `.github/workflows/*`, `.mcp.json` (project-scoped MCP servers, for
     **Browser → Harness**), `CLAUDE.md`, `README`, and `docs/`
   - existing `.claude/skills/*`: they usually hold the hard-won quirks; move the
     facts into the profile and leave any project-only workflow in the local skill.
     One with the same name as a skill of an enabled kit plugin loads beside the
     kit's: step 7's check lists those. Once its facts are in the profile, and
     with the user's go-ahead, delete it, or rename it if it holds a workflow only
     this repo has
   - `git branch -r`, `gh pr list --state all --limit 10` for base branch and PR style
4. Verify what you can cheaply: run the ready check against a running server, confirm
   the baseline commands and the **Run → Start** command exist (not just "planned").
   Mark anything unverified with `(unverified)`. Once the app runs, follow the README's
   quick start once from a fresh worktree: it catches steps that only work on a
   machine that's already set up. For example, a framework may read `.env` files from
   the **app's** directory in a monorepo, not the root, so "copy `.env.example` to
   `.env.local`" at the root does nothing. Afterwards, stop anything the quick start
   started (`run-locally` step 5) and remove the worktree.
5. Write `n/a` for sections that don't apply. Leave an HTML comment where you need the
   user's answer, then ask them about all of those in one message.
6. No secrets, tokens, or passwords. Point to where they live (`.env`, a keychain
   entry) instead. No absolute machine paths (a file in someone's home or Documents
   folder) either: they leak personal details and break on every other machine. Use
   repo-relative paths, and put documents the repo depends on inside it (gitignored if
   private).
7. Run **Check installs** (below).

## Update

- Change only the lines that are now wrong or missing; keep the headings.
- After a kit release, or when kit skills are missing, run **Check installs** (below).
  Before updating a plugin, read what changed: its `CHANGELOG.md` says what each
  version asks of this repo (for a plugin that's behind, the check prints the
  entries above the installed version, and the file's path).
- Run `check-profile.sh` (at `<this skill's base directory>/check-profile.sh`, not in the repo; right after an update, the
  copy **Check installs** step 5 names) from the repo: it compares the
  profile's headings and lines with `template.md` and lists what's `missing`. Add
  each from the template and fill it in from the repo, or write `n/a`. An `extra`
  line is one no kit skill reads: this repo's own, or a name the template has
  since changed. A `move` means the profile still has a `## Kit candidates`
  section, which the template no longer does: move it out (**The Kit candidates
  file**, below). A `comment` means the candidates file's format comment and the
  template's differ: the newer is right, which is the template's once this repo's
  `kit-dev` is up to date.
- Lessons go in through the `wrap-up` skill's step 3 (`work-step` runs it before
  each PR, `wrap-up` at the end of a session), which decides whether each belongs
  here, in `CLAUDE.md`, or in the Kit candidates file.
- When a kit skill hits a quirk that cost time (a hang, a port clash, a flaky
  command), add one line under that section's **Quirks** / **Tool quirks** / **CI quirks** so the next
  session doesn't rediscover it.

## Check installs

Do this when setting the kit up, after a kit release, and whenever a kit skill is
missing (`Unknown skill: kit-dev:work-step`) or seems out of date. `enabledPlugins` in
`.claude/settings.json` installs nothing by itself, and an enabled plugin that was
neither installed for this project nor fetched fails silently. Trusting the folder
may fetch them from a marketplace the settings declare, and their skills load, but
the check below calls them `MISSING` until a project-scope install records them.

1. Run `check-installs.sh` (at `<this skill's base directory>/check-installs.sh`, not in the repo) from the repo. It refreshes the
   catalog, then reports each enabled plugin as `ok`, `BEHIND`, `MISSING`,
   `MAIN-ONLY` (a worktree whose install is recorded only for the main checkout), or
   `NO-CATALOG`, and prints the fix commands. `--offline` skips the refresh and
   compares with the cached catalog, which is usually what's stale: its `ok` reads
   `ok (cache)`. `--tsv` prints the same statuses as rows for a script to read.
   **Before running a fix command,** read what the report says changed: for each
   plugin that is `BEHIND` it prints that plugin's `CHANGELOG.md` entries above the
   installed version (and the file's path), and one of them may ask something of
   this repo. Tell the user what each asks.
2. The fix commands can reorder `.claude/settings.json` (and `settings.local.json`,
   if the repo has one). Copy them to the scratchpad (or a `mktemp -d` if there isn't one, its printed path written into each command: a variable doesn't outlive one) first, and if the parsed content is unchanged afterwards, copy it back (never
   `git checkout` it, which would also discard the user's uncommitted edits).
3. Rerun the check until it exits 0, then tell the user to `/reload-plugins` in open
   sessions. An install isn't proof the skills load: for a free offline check, load `work-step`
   only to open `checking-tools.md` at its base directory with Read, not by searching.
4. The report also lists each local skill that has the name of an enabled kit
   skill (both load). Tell the user, and settle each as **Create** step 3 says,
   with their go-ahead.
5. Run the profile check the report names (`bash <catalog>/…/check-profile.sh`):
   a release can add a profile line, and the skill that needs it stops to ask when
   it isn't there. Use that copy, not the one in this skill's directory: until
   `/reload-plugins`, this session still holds the release it started with, and
   its template. Exit 1 lists what to add (**Update**, above).
6. If the report lists rules to add to `permissions.ask`, show them to the user and,
   with their go-ahead, add them to `.claude/settings.json`, keeping what's there.
   Claude Code then asks before each command they match, even in auto mode.
   `work-step` asks before a push or a new PR, but only in a session that loaded it: in one
   repo, an agent handling follow-up edits never did, and pushed two branches and
   opened two PRs unasked. Rules in the user's own `~/.claude/settings.json` count
   too, for that user only. If they decline, leave it: the note doesn't fail the
   check. Tell them what it means:
   - The rules match the command's text: `git push`, also after `git -C <dir>`; `gh pr`
     with `create`, `edit`, `merge`, or `close`; `gh workflow run`. Other forms
     (`git -c … push`, `gh pr ready`, `gh run rerun`, a script that pushes) get past them. They're a
     prompt, not a security boundary. The `git -C` rules can also ask for nothing: any
     `git -C` command with the word `push` later in it matches (`stash push`).
   - A session watching CI unattended (`kit-ci:watch-pr-ci`, if it's enabled) waits at
     each push and PR edit for an answer, and a run that can't prompt is refused them.
   - With them, `work-step` stops asking in chat before its own pushes and PR: the
     prompt is the go-ahead (`work-step` step 7).
7. If anyone uses this repo on a model with a 200k-token context window, offer to set
   `"skillListingBudgetFraction": 0.03` in `.claude/settings.json`, with the user's
   go-ahead, unless it's already that high there. A value in `settings.local.json`
   overrides that file's, and that file's overrides the user's own
   `~/.claude/settings.json`; the local and user files count for this user only, so
   say so if one of them has a different value. Claude Code gives its list of skills
   1% of the window. At 200k its built-in skills filled that in each repo checked, and
   every kit skill was listed by name only, with nothing to say when to use it. At 3%
   (about 4k more tokens a session there) all of them kept their descriptions.
   `/context` shows it: a kit skill at "< 20" tokens has lost its description. On a
   1M-token window they kept them without the setting.

8. If `kit-dev` is enabled, read the repo's instruction files that Claude Code loads
   at launch (`CLAUDE.md`, `.claude/CLAUDE.md`, `CLAUDE.local.md`, each
   `.claude/rules/*.md` with no `paths:` in its frontmatter, and any file they import
   with `@path`). If none already sends changes to
   `work-step` (in their own wording is fine), offer this line, and add it with the
   user's go-ahead to the one the repo already keeps its rules in (`CLAUDE.md` at the
   root if there is none yet):

   ```markdown
   - Every change to how the app behaves goes through the `kit-dev:work-step` skill, however small (a one-line rule, a changed default): load it before the first edit.
   ```

   Asked for a small change, an agent often just makes the edit, with no skill
   loaded: no baseline, no test, no review. `CLAUDE.md` is in every session, on every
   model. On Sonnet, a one-line rule ("charge at least 50 cents") loaded `work-step`
   in 10 runs of 10 with the line and in none of 10 without it. If they decline,
   leave it: nothing records the answer, so a later check offers it again.
9. Offer `permissions.allow` rules for the commands the profile's **Test** section
   names (**Baseline (all gates)**, **Unit / one test**, **Scoped runs**), so a session
   doesn't stop to ask before each gate run. Skip a line that's `n/a`, still a template
   comment, or marked `(unverified)` (**Create** step 4). No mark means the command was
   found in the repo, not that it has run: say which ones you haven't seen run. List the
   rules, and with the user's go-ahead add those still missing to `.claude/settings.json` (shared through git)
   or `.claude/settings.local.json` (this user only), keeping what's there. Tell them
   what a rule allows: the gate runs what the repo says it runs (a `package.json`
   script, a test config), and the agent can edit those files, so a rule saves a
   prompt; it doesn't limit what runs. How
   Claude Code reads them (its permissions docs):
   - **One rule per command, as written:** `Bash(npm run lint)` matches that command
     alone. A chained **Baseline** (`a && b && c`) runs without a prompt only when each
     part has its own rule. Where a command takes arguments (a test file, a name
     filter), end its rule with a space and `*`, after the subcommand:
     `Bash(npx vitest run *)`. Without the space, `*` also matches a longer name.
     A task runner's task and package stay written out, one rule for each
     (`Bash(pnpm --filter web test)`): `*` there would allow any task or script.
   - **Never a rule that runs anything:** `Bash(npm run *)`, `Bash(npx *)`, an
     interpreter or a shell with `*` (`Bash(python *)`), a task runner or workspace
     filter with `*` (`Bash(npx turbo run *)`, `Bash(pnpm --filter *)`). `npx` and similar runners
     aren't stripped, so such a rule matches whatever follows.
   - **Auto mode drops broad rules like these, and some narrow ones:** an interpreter
     or `npx` with an option before the `*`, such as `Bash(python -m pytest *)`,
     `Bash(node --test *)`, or `Bash(npx --no-install vitest run *)` (observed on CLI
     2.1.332). Kept: the tool's own name, if the repo runs it that way (`Bash(pytest *)`),
     or the command with no `*`, which still asks when a file or filter is added.
   - **The ask rules from step 6 still win:** a command that matches both prompts.
     Don't add an allow rule for a push or a PR command.
   - A project's allow rules apply only once the folder is trusted.

   For the read-only commands and MCP calls sessions keep asking about, point to
   Claude Code's built-in `/fewer-permission-prompts` (its commands docs): it scans
   past sessions for those and adds an allowlist to `.claude/settings.json`.

## The Kit candidates file

General lessons for the shared kit live in `.claude/kit-candidates.md`, one lesson each,
in the format its opening comment defines. They aren't in the profile, so the skills
that read the profile at every start don't read the whole list too. Only `wrap-up`
(and a skill that points to it) writes there, and only the kit's harvest and **Apply
a harvest report** change a line's status.

- **No file yet:** copy `kit-candidates-template.md` (at `<this skill's base directory>/kit-candidates-template.md`, not in the repo) to
  `.claude/kit-candidates.md`. Do this when the first candidate is written, not
  before: an empty file helps no one.
- **The profile still has a `## Kit candidates` section** (profiles written before the
  file existed do). Move it, once, with the user's go-ahead like any profile change:
  1. Create the file from the template if there is none.
  2. Copy every line under the section, except its comment and a "none yet", to the
     end of the file, in order, as written (the file's own "none yet" goes when the
     first line arrives). Skip a line the file already has word for word, and a
     sentence that only says the section doesn't apply ("n/a").
  3. If a line being moved has an ID the file already uses, give the later-dated of
     the two the next free number (one more than the highest `KC-` in the file and
     the section together), and tell the user.
  4. Delete the section from the profile: its heading, its comment, and its lines.

  A patch from the kit (**Apply a harvest report**) does the same move: if one is
  on its way, apply it instead of moving by hand.

## Apply a harvest report

After a kit harvest PR merges, the user may bring its report: a status for each Kit
candidates line it decided (`covered kit#<PR>`, `deferred`, or `declined`), listing
lines in the older format by date and first words. The report also says what each
deferred line waits on and why each declined one was declined: that goes to the
user, not into the line. Apply it only with the user's
go-ahead, on a branch.

**If it comes as a patch the kit made for this repo:** it carries the statuses only
(ask the user for the report if a reason is needed). It changes
`.claude/kit-candidates.md` (creating it if needed), and the profile too when that
still has a `## Kit candidates` section to move out or lacks template lines. Its
first line names the commit it was made against. If the default branch has moved
past that commit, a line added since could get the same ID as one the patch assigns:
ask for a fresh patch instead. Otherwise check it applies
(`git apply --check <patch>`), apply it, read the diff, and fill in the `TODO` lines
it added (template lines this profile lacked).

**By hand,** in this order (the same one the kit's patch uses). If the profile still
has a `## Kit candidates` section, move it first (**The Kit candidates file**):

1. If two lines share an ID (two branches added one at once), give the later-dated one
   the next free number (one more than the highest `KC-` in the file now), and tell
   the user.
2. Give every older-format line an ID the same way, in the order the lines appear: the
   decided ones get their status, the rest `[open]`.
3. Set each decided line's status. Shrink a **covered** line to
   `- KC-<n> [covered kit#<PR>] YYYY-MM-DD (<target>): <one-line summary>`, dropping
   the Evidence part but keeping "Local skill: `.claude/skills/<name>/`." if the line
   named one (the kit now holds that skill: delete the local one once this repo has
   the release); keep a deferred or declined line whole, since its evidence still
   matters. Never delete a line: its ID would be reused.
4. Replace the file's opening comment with the one in
   `<this skill's base directory>/kit-candidates-template.md` if the two differ, or add it if there's none.

## Keep it short

The profile is read at the start of most kit skills. Aim for under ~150 lines.
Long procedures (database setup, credential rotation) belong in a local skill or doc
the profile links to. Kit candidates have their own file for the same reason.
