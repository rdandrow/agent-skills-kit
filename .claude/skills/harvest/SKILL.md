---
name: harvest
description: Pull general lessons from the repos that use the kit back into the kit's shared skills. Scan each source repo's local skills, project profile (including Kit candidates), and CLAUDE.md across all branches since the last harvest, sort each change into kit material vs. project-only, write the kit changes without project names, and open a PR. Use when asked to "harvest", "sync from the repos", "check what changed in the project skills", or "update the kit from the source repos", and before tagging a release.
---

The kit stays useful only while it keeps learning from the repos that use it. This
skill is that loop: lessons land in a project first (through work, reviews, and
`kit-dev:wrap-up`), then come back here in general form.

**This repo is public. The source repos may not be.** Nothing that identifies a
source repo goes into this repo, its commits, or its PRs: no repo names, product names,
paths, ports, private commit hashes, or PR numbers. Keep the detailed source mapping in
your chat summary to the user.

## 0. Setup

Two gitignored local files drive this skill:

- `.harvest-sources`: one source repo per line, `<path> <last-harvest timestamp or ->`.
  If it's missing, ask the user which repos use the kit and create it.
- `.forbidden-terms`: the names that must never appear in `plugins/`. Every source
  repo's name, former names, and product names belong here. Add any that are missing.

## 1. Scan

```sh
scripts/harvest-scan.sh                    # since each source's last harvest
scripts/harvest-scan.sh --since <date>     # or a fixed window
```

For every source, this lists each changed agent file (local skills, profile,
`CLAUDE.md`) across **all branches**, with its newest commit. It flags changes that
aren't on the default branch yet, and uncommitted edits.

- Always take the **newest version** of a file, wherever it lives.
- If the newest version is only on an unmerged branch or is uncommitted, it may still
  change. Bring it over only if the lesson is clearly settled, and tell the user it's
  ahead of that repo's default branch.

## 2. Read the changes

For each flagged file, read the diff since the last harvest **and the commit
messages**. The messages usually explain why, and the why is the lesson.

```sh
git -C <src> log --all --since=<last> --format='%h %ad%n%B' --date=short -- <file>
git -C <src> diff <old>..<newest> -- <file>
```

Also read each profile's **Kit candidates** section. Those entries are lessons that
someone already flagged as general.

## 3. Sort each change

| The change is… | Action |
|---|---|
| A better workflow step, guardrail, or trap in a common tool (Playwright, GitHub Actions, Dependabot, git, package managers) | Bring it into the matching kit skill |
| A fact about that repo (its command, port, package pin, env var) | Leave it. If it's a *kind* of fact other repos will also have, add a line to `template.md` for it |
| A procedure only that repo needs | Leave it in the repo's local skill |
| Already covered by a kit skill | Skip it, and note that in the report |
| Contradicts current kit guidance | Don't pick a side yourself. Show the user both, with the evidence for each |
| A whole new workflow that two or more repos have built separately | Propose a new kit skill to the user before writing it |

Also report any **duplicates**: a source repo's local skill that a kit plugin now
covers. Those are candidates for the repo to delete once it adopts the kit.

## 4. Write the kit changes

- Generalize. Remove names, paths, ports, and exact scripts. Point to a profile line
  instead.
- **Keep the evidence, made anonymous.** "A leftover preview server made an e2e test
  pass with no rebuild" teaches more than "don't reuse servers".
- Put each lesson in the one skill where an agent will be reading at the moment it
  matters, and cross-reference rather than copying.
- Follow `CLAUDE.md`'s rules for kit skills: profile-first, namespaced
  cross-references, under ~250 lines.
- Bump `version` in each changed plugin's `plugin.json`: patch for wording and
  lessons, minor for new skills or template lines, major for renamed or removed
  template headings or skills.

## 5. Check, commit, PR

```sh
git switch -c chore/harvest-<YYYY-MM-DD>
scripts/check.sh
```

- **Commit message and PR body:** describe the lessons, citing "a consuming repo"
  rather than names. Include a table of lesson → kit skill, and list what was skipped
  and why, also without names.
- Push and open the PR **only with the user's go-ahead**.

## 6. Close the loop

- Update `.harvest-sources` with this harvest's cutoff timestamp for each source you
  scanned. That's the latest commit time you reviewed, not the current time, so
  nothing committed during the harvest is missed.
- Tell the user, per source repo:
  - which **Kit candidates** lines are now covered and can be deleted once this PR
    merges
  - which local skills duplicate kit skills
  - anything you brought over that's still unmerged in that repo

  Don't edit the source repos yourself unless the user asks, and then do it on a branch
  in that repo.

## Report

End with a table the user can check against the source repos. This goes in chat
only, never in this repo:

| Source | File @ commit | Lesson | Kit change (or skip reason) |
|---|---|---|---|
