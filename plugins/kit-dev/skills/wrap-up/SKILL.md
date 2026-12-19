---
name: wrap-up
description: End a work session cleanly. Stop what you started, report the repo's state, record each lesson where it belongs (project profile, CLAUDE.md, a local skill, or the Kit candidates file for the shared kit), and write a short handoff. Use when the user says "wrap up", "let's stop here", "end of session", or "we're done for today", after a PR is opened or merged, and before ending any long session that started servers or learned something the hard way.
---

A session isn't finished when the code is. It's finished when the machine is back the
way you found it, the repo state is clear, and anything learned the hard way is written
down where the next session will find it.

Read `.claude/project-profile.md` first: **Run** (what to stop), **Branching** (base
branch), and **Plan** (its **Conventions skill** line). If the profile is missing, do the cleanup
and handoff anyway, and offer to create it with the `project-profile` skill. Lessons
for the shared kit go in `.claude/kit-candidates.md`, not the profile: open that file
only in step 3, and only if there's a candidate to write.

**Don't commit, push, or open PRs during wrap-up unless the user says to.** Wrap-up
writes notes and reports state. It doesn't ship.

## 1. Stop what you started

Go through the session's own actions, not a guess about the machine:

- **Background tasks** you launched (dev servers, watchers, `gh run watch`). Stop each
  one, or say why it should keep running.
- **Servers and services**: follow `run-locally` step 5. Stop only what you started,
  leave what was already running, and check that nothing was set to start at login.
- **A browser that a browser MCP server opened for this session**: close it with the
  server's close tool (`kit-browser:browser-check`'s **Cleanup**, if it's enabled).
  Never the user's own browser, and not the server process.
- **Sessions left by headless runs** (`claude -p` trials run without
  `--no-session-persistence`): each working directory gets one under
  `~/.claude/projects/`. For each directory made only for such runs (purge deletes
  every session recorded there: never a worktree you or another session worked in),
  before removing it, run `claude purge --dry-run <dir>`, then `claude purge -y <dir>`, with `<dir>` as
  `pwd -P` prints it there; for one already removed, write that form out (on macOS,
  `/tmp` and `/var` are under `/private`, and purge given the short form finds
  nothing); never `--all`, nor another's directory.
- **Worktrees and scratch files**: `git worktree list` (remove the ones you added),
  scratch specs or checks in the repo (`_scratch-*`), and mutated files from mutation
  checks (`git diff` must show only intended changes).
- **Stashes**: `git stash list`. Never drop a stash you didn't create.
- **Scheduled things**: any `/loop`, cron, or scheduled agent you created. Remove it
  unless the user asked for it to keep running.

## 2. Report the repo's state

```sh
git status --short
git log --oneline --branches --not --remotes       # commits on ANY local branch not on a remote
git branch -vv | grep -v '\[origin/'               # local branches with no upstream at all
gh pr list --author @me --state open --limit 10
gh pr checks <n>                                  # for this session's PR, if any
```

Report each of these:

- uncommitted changes, and whether they're intended
- unpushed commits, including whole branches that were never pushed. That work exists
  only on this machine, so say so plainly
- this session's PR and its CI state
- anything the user needs to decide (merge, a product question, a placeholder)

If CI is still running, give the run URL rather than waiting on it.

## 3. Record lessons

Look back over the session for:

- things that **cost time**: a hang, a wrong command, a port clash, a flaky step, a
  misleading error
- **corrections from the user** ("no, we do it this way", "don't do that again")
- **decisions** the user made that future sessions shouldn't re-ask

Skip anything already written down, anything you'd figure out in seconds next time,
and anything that only mattered to this session.

Record each lesson in **exactly one** place. The one exception is a portable
procedure (the fourth row): it lives in a local skill, and a Kit candidate line
points to it.

| The lesson is… | Write it to |
|---|---|
| A fact or quirk about this repo (command, port, flag, tool behavior) | `.claude/project-profile.md`, under the matching section's **Quirks** / **Tool quirks** / **CI quirks** / **Tooling traps** line |
| A rule for anyone working in this repo (convention, decision, guardrail) | `CLAUDE.md`, or the profile's **Conventions skill** if the repo has one |
| A multi-step procedure only this repo needs | A local skill in `.claude/skills/`, linked from the profile |
| A multi-step procedure that would work in another repo with different facts | A local skill, as above, **and** a Kit candidate line that points to it (target `new: <plugin>:<name>`) |
| The user's personal preference or working style, across projects | Your memory system, if one is available. Not the repo |
| A general lesson that would help any repo (a better workflow step, a trap in a common tool) | `.claude/kit-candidates.md`, so the kit's harvest step picks it up |

How to write each entry:

- **One lesson per entry, in a line or two, with evidence** (a longer Kit candidate
  is laid out as that file's comment says). State the rule, then why it's true: what
  happened, ideally with the commit or PR. "`reuseExistingServer: false`: a leftover
  preview made an e2e test pass without rebuilding (<commit or PR link>)" beats "be
  careful with servers".
- **Kit candidates** go in `.claude/kit-candidates.md`. **Before the first one:** if
  that file doesn't exist, or the profile still has a `## Kit candidates` section
  (where they lived before they had their own file), do the `project-profile`
  skill's **The Kit candidates file** first. It creates the file from its template
  and moves the old section's lines over, so the numbering carries on. Moving the
  section changes the profile: ask the user before doing it, as that section says.
  Each one gets an ID, a status, a date, and a target, the kit skill it would
  change:
  `- KC-12 [open] 2026-11-28 (kit-testing:playwright-debug): <lesson>. Evidence: <commit/PR>`.
  One lesson per entry; how a longer entry is laid out is in the file's opening comment.
  For a procedure or guidance no kit skill holds, the target names the skill it
  could become, `(new: <plugin>:<name>)`, with the plugin whose skills are closest;
  if it lives in a local skill here, say where in the lesson
  (`.claude/skills/<name>/`).
  The ID is one more than the highest `KC-` in the file (`KC-1` for the first),
  even if it still has lines in the older format without IDs; never reuse
  one. A new line is always `[open]`, and replaces the file's "none yet". Keep the
  evidence specific here, because the
  harvest step removes project names when it brings the lesson into the kit. The
  other statuses (`covered kit#<PR>`, `deferred`: the kit is waiting on something
  the harvest named, `declined`) are set from a harvest's
  report (`project-profile`'s **Apply a harvest report**). The comment at the top of
  the file defines the format: leave it as it is (a harvest's report brings it up
  to date).
- **Update an open candidate instead of adding a second one** about the same lesson,
  including one `work-step` wrote earlier in the session (its step 7 records lessons
  before each PR): more evidence makes the line stronger. Don't change a line whose status isn't open;
  if the lesson came back, add a new line that points to the old ID.
- **Fix wrong notes instead of adding to them.** If a lesson contradicts an existing
  line, update that line. The exception is a Kit candidate a harvest already decided
  (any status but open): add a new open line that names the old ID and says what was
  wrong, so the next harvest sees the correction.
- **No secrets**, tokens, passwords, or real user data, anywhere.

Edits to tracked files (profile, Kit candidates file, `CLAUDE.md`, skills) are changes like any other. Show
the user the diff. Commit them only with the user's go-ahead: on the current branch if
they relate to its work, otherwise on a small `chore/` branch. (When `work-step`
sent you here before a PR, they belong to that item's commits: its rules apply.)

## 4. Handoff

End with a short summary the next session (or the user) can act on:

```markdown
**Done:** <what shipped or is ready, with PR links>
**In progress:** <branch, what's left, where it stopped>
**Next:** <the next plan item or the first step to resume>
**Waiting on you:** <decisions, approvals, merges>
**Left running:** <anything you intentionally didn't stop, or "nothing">
**Recorded:** <each lesson and where it went, or "nothing new">
```

Keep it short. The details live in the PR, the plan, and the notes you just wrote.
When it tells the next session to copy something from elsewhere (another repo's
ruleset, a setting, a file), say whether you saw it exist, and when: in one repo a
handoff said to copy another repo's ruleset, which that repo didn't have.
