---
name: project-profile
description: Create, fill in, or update this repo's .claude/project-profile.md, the file of project facts (commands, ports, base branch, plan source, test and browser tooling) that every agent-skills-kit skill reads. Also checks that the kit plugins are installed and current for this repo. Use when a kit skill reports the profile is missing or has a gap, when setting up the kit in a new repo, when kit skills are missing ("Unknown skill") or may be out of date, or after the project's commands, ports, or conventions change.
---

Every kit skill holds a workflow; `.claude/project-profile.md` holds the facts that
workflow needs for this repo. Skills read it instead of guessing, so a wrong profile
means wrong commands everywhere. Fill it in from evidence, not assumptions.

## Create

1. If `.claude/project-profile.md` exists, go to **Update** instead.
2. Copy `template.md` (next to this file) to `.claude/project-profile.md`.
3. Fill each section from the repo itself:
   - `package.json` / `composer.json` / `Makefile` / `pyproject.toml` scripts
   - framework config (`vite.config.*`, `astro.config.*`, `playwright.config.*`, `phpunit.xml`, ...)
   - `.github/workflows/*`, `CLAUDE.md`, `README`, and `docs/`
   - existing `.claude/skills/*`: they usually hold the hard-won quirks; move the
     facts into the profile and leave any project-only workflow in the local skill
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
- Compare the profile's headings with `template.md`. If the template gained a heading
  or line since this profile was written (for example **Kit candidates**), add it.
- Lessons from the end of a session go in through the `wrap-up` skill, which decides
  whether each belongs here, in `CLAUDE.md`, or in **Kit candidates**.
- When a kit skill hits a quirk that cost time (a hang, a port clash, a flaky
  command), add one line under that section's **Quirks** / **Tool quirks** / **CI quirks** so the next
  session doesn't rediscover it.

## Check installs

Do this when setting the kit up, after a kit release, and whenever a kit skill is
missing (`Unknown skill: kit-dev:work-step`) or seems out of date. `enabledPlugins` in
`.claude/settings.json` doesn't install anything, and an enabled plugin that isn't
installed for this project fails silently.

1. Run `check-installs.sh --refresh` (next to this file) from the repo. It refreshes the
   catalog, then reports each enabled plugin as `ok`, `BEHIND`, `MISSING`,
   `MAIN-ONLY` (a worktree whose install is recorded only for the main checkout), or
   `NO-CATALOG`, and prints the fix commands. Without `--refresh` it compares with the
   cached catalog, which may be stale.
2. The fix commands can reorder `.claude/settings.json`. Copy it to the scratchpad
   first, and if the parsed content is unchanged afterwards, copy it back (never
   `git checkout` it, which would also discard the user's uncommitted edits).
3. Rerun the check until it exits 0, then tell the user to `/reload-plugins` in open
   sessions.

## Keep it short

The profile is read at the start of most kit skills. Aim for under ~150 lines.
Long procedures (database setup, credential rotation) belong in a local skill or doc
the profile links to.
