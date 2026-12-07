---
name: harvest
description: Pull general lessons from the repos that use the kit back into the kit's shared skills. Scan each source repo's local skills, project profile, Kit candidates file, and CLAUDE.md across all branches since the last harvest, sort each change into kit material vs. project-only, write the kit changes without project names, and open a PR. Use when asked to "harvest", "sync from the repos", "check what changed in the project skills", or "update the kit from the source repos", and before merging a plugin version bump (CI tags releases automatically after merge).
---

The kit stays useful only while it keeps learning from the repos that use it. This
skill is that loop: lessons land in a project first (through work, reviews, and
`kit-dev:wrap-up`), then come back here in general form.

**This repo is public. The source repos may not be.** Nothing that identifies a
source repo goes into this repo, its commits, or its PRs: no repo names, product names,
paths, ports, private commit hashes, or PR numbers. Keep the detailed source mapping in
your chat summary to the user.

## 0. Setup

This skill relies on gitignored local files:

- `.harvest-sources`: one source repo per line, `<path> [<date>]`. The optional date
  only sets the starting point for that repo's first harvest. If the file is missing,
  ask the user which repos use the kit and create it.
- `.harvest-state/`: per source repo, under the id the scan gives it: the branch tips
  each harvest reviewed (`.tips`, `.pending`: the scan's, never edited by hand), this
  harvest's decisions (`.decisions`: you write it, section 6), the cleanup patch
  (`.patch`: `scripts/harvest-cleanup.sh` writes it), and the project-only local
  skills (`.local-skills`: you write it, `promotion-gate.md` section 4). Also
  `ideas.status`: the ideas that met their bar at the last scan, for the status.
- `.forbidden-terms`: names that must never appear in anything published here. Every
  source repo's name, former names, and product names belong in it. Add any that are
  missing.
- `.harvest-ideas`: kit changes waiting on a decision or on more evidence (the format
  is in `scripts/harvest-scan.sh`'s header; what a block must hold, in `promotion-gate.md`). Repo names are fine in it; it's never
  published.

## 1. Scan

A session in this repo starts with a short status from `scripts/kit-status.sh`: which
source repos have agent-file commits since the last harvest, which still keep Kit
candidates in the profile, which deferred ideas are
due for review or met their bar at the last scan, and how many installs are behind. It reads local refs
only; the scan below fetches.

```sh
scripts/harvest-scan.sh                    # everything not reviewed by an earlier harvest
scripts/harvest-scan.sh --since <date>     # or a fixed window, ignoring saved state
```

For every source, the scan lists each changed agent file (local skills, profile,
Kit candidates file, `CLAUDE.md`) across all local and remote branches. For each file it shows the newest
commit and the version the last harvest saw (**diff from**). It flags changes not yet
on the default branch, and it lists uncommitted edits and stashes, which it doesn't
scan.

When a repo's candidates changed, the scan also lists its **Kit candidates to read**
(`scripts/kit-candidates.sh`), from every branch with new commits to them (not one the default branch already contains), each compared
with every version the last harvest saw. Candidates live in `.claude/kit-candidates.md`.
They used to be a section of the profile, and the scan still reads one that's there:
the two count as one list, and the source is flagged ("still in the profile") until
its default branch has moved them (the cleanup's patch does it, section 6). The list shows `NEW` lines, `CHANGED` open lines (and
deferred lines with new evidence), `DUP-ID` (an ID used twice, in one version, reused
for a different line, or new on two branches), and `MALFORMED` lines, marked `[only on: <branch>]` when they aren't on the
default branch. A harvest's report being applied (a covered line shortened, a status
set, an older line given its ID, a duplicate renumbered, a line moved from the profile to the file) isn't
listed. The list is a starting point,
not the whole input: lessons also arrive in profile sections and local skills,
which only the file diff shows.

Last, it prints the **deferred ideas** from `.harvest-ideas` that are due for review
(their `review-by:` date has come) or whose evidence now meets their bar: the repos
listed in the idea, plus every source with an open, deferred, or older-format
candidate line matching the idea's pattern (marked `(new)`; reported as "also shows
in" for an idea with no bar). The pattern is a hint: read the matching lines first.

"Already harvested" means reachable from the branch tips the last harvest reviewed,
not older than a date. So a commit made before the last harvest but pushed after it
still shows up.

- Always take the **newest version** of a file, wherever it lives.
- If the newest version is only on an unmerged branch or is uncommitted, it may still
  change. Bring it over only if the lesson is clearly settled, and tell the user it's
  ahead of that repo's default branch.

## 2. Read the changes

For each flagged file, read the diff since the last harvest **and the commit
messages**. The messages usually explain why, and the why is the lesson.

```sh
git -C <src> diff <diff-from> <newest> -- <file>     # both commits come from the scan
git -C <src> log --format='%h %cd%n%B' --date=short <diff-from>..<newest> -- <file>
```

If **diff from** is "none", the file is new since the baseline, so read the whole
file at `<newest>`. When a file changed on more than one branch, the scan's newest is
only one of them. Run `git -C <src> log --branches --remotes --not <diff-from> -- <file>`
to see every new commit.

Check the uncommitted edits and stashes the scan listed with the user before treating
them as lessons. They aren't settled yet.

Also read each repo's Kit candidates: `.claude/kit-candidates.md`, and the profile's
`## Kit candidates` section where a repo still has one. Those entries are lessons that
someone already flagged as general. Each line is
`- KC-<n> [<status>] <date> (<target>): <lesson>. Evidence: …`
(the format is in the comment at the top of
`plugins/kit-dev/skills/project-profile/kit-candidates-template.md`):

- `[open]` lines are this harvest's to sort, along with lines in the older format
  that have no ID. An older-format line may already have been decided by an earlier
  harvest that the repo hasn't applied yet: search the kit (`git log --grep`, or the
  target skill) for the lesson before sorting it again, and report it as covered by
  that PR if so.
- **Every open line gets a decision at this harvest**: taken, declined with a
  reason, proposed to the user, or deferred with a condition and a review date.
  `promotion-gate.md` (next to this file) has the four, how each is reported, and
  what a deferred idea's block in `.harvest-ideas` must hold: every repo where it
  came up, `waiting-on:`, and `review-by:`. When the scan says an idea is due or
  meets its bar, put it to the user: take it (a new skill goes through the gate),
  decline it, or set a new date. Its last section has two checks for every harvest.
- A line whose target is `new: <plugin>:<name>` proposes a new skill, and names the
  local skill it came from if there is one (`.claude/skills/<name>/`): read that
  skill too. Older lines say just `new`, or name a plugin loosely.
- `[covered kit#…]`, `[deferred]`, and `[declined]` lines were decided by an earlier
  harvest: skip them (a deferred one comes back through its idea's block). A correction arrives as a new open line naming the old ID
  (`kit-dev:wrap-up` says so). Shrinking a covered line to its summary isn't a change.
- **Read every source's `[deferred]` lines before sorting any source's open ones.** A
  deferred idea from one repo plus a matching open line from another is stronger
  evidence for the same change: record both repos in its `.harvest-ideas` block.
- Two lines with the same ID mean two branches added one at once, or one was added
  to the file while another sat in the profile's old section: tell the user. The
  cleanup (section 6) gives the later-dated one the next free number in its patch. To
  decide one of the pair, key the decision by that ID plus words only it has.

## 3. Sort each change

| The change is… | Action |
|---|---|
| A better workflow step, guardrail, or trap in a common tool (Playwright, GitHub Actions, Dependabot, git, package managers) | Bring it into the matching kit skill |
| A fact about that repo (its command, port, package pin, env var) | Leave it. If it's a *kind* of fact other repos will also have, add a line to `template.md` for it |
| A procedure only that repo needs | Leave it in the repo's local skill |
| Already covered by a kit skill | Skip it, and report it as covered by the PR that added the text |
| Contradicts current kit guidance | Don't pick a side yourself. Show the user both, with the evidence for each. Undecided by the end of the harvest: deferred, waiting on their decision |
| A workflow or guidance no kit skill holds | Follow `promotion-gate.md` (next to this file): sort it (workflow, guidance, or one framework's how-to), then take it through the gate. One repo's evidence is enough; a second repo is extra evidence, not a requirement |

The scan also flags **local skills**: one the kit duplicates or took (`⚠`), and one no
harvest has decided (`●`). Decide each before the harvest ends (`promotion-gate.md`, section 4).

## 4. Write the kit changes

- Generalize. Remove names, paths, ports, and exact scripts. Point to a profile line
  instead.
- **Keep the evidence, made anonymous.** "A leftover preview server made an e2e test
  pass with no rebuild" teaches more than "don't reuse servers".
- Put each lesson in the one skill where an agent will be reading at the moment it
  matters, and cross-reference rather than copying.
- **Check it against the tool before you write it down.** A lesson from a source repo
  is one repo's experience with one version of a tool, and may be a workaround for
  something else. For every command, flag, or tool behavior the lesson recommends,
  read the tool's `--help`, official docs, or source and confirm it does what the
  lesson says, on every platform the kit text will cover. Keep a note of what
  confirmed each one: the PR's test plan lists them under **Checked against the
  tool**. If you can't check one, write "unverified" next to it in the skill text.
- **Trial a behavior change before the PR.** If a lesson changes what a skill does (a
  command it runs, what it stops or deletes, its order of steps), run the changed
  skill once, headless, as `CLAUDE.md`'s **Before opening a PR** describes, and
  summarize the recording with `summarize-run.sh` (next to this file). Where
  to run it is decided there too: a throwaway repo in the scratchpad if that can show
  the behavior; a throwaway worktree of the source repo, from its base branch, only
  when the behavior needs that repo's setup. Never its checkout. Scan the summary with
  `scripts/scan-terms.sh` before any of it goes into the PR.
- Follow `CLAUDE.md`'s rules for kit skills: profile-first, namespaced
  cross-references, under ~250 lines.
- Bump `version` in each changed plugin's `plugin.json`, at the level `CLAUDE.md`'s
  **Releasing** sets (most lessons are a patch; a new template line is minor), with its `CHANGELOG.md` entry.

## 5. Check, commit, PR

```sh
git switch -c chore/harvest-<YYYY-MM-DD>
scripts/check.sh
```

- **Commit message and PR body:** describe the lessons, citing "a consuming repo"
  rather than names. Include a table of lesson → kit skill, list what was skipped
  and why, also without names, and the **Checked against the tool** list and **Trial run** summary from
  section 4.
- Before pushing, scan the PR title and body in their own step:
  `scripts/scan-terms.sh <body-file>` and `printf '%s\n' "<title>" | scripts/scan-terms.sh -`.
  The pre-push hook (`scripts/install-hooks.sh`) covers commits and branch names, but
  not PR text. Harvest titles are the likeliest place for a repo name to slip in.
- A harvest PR is a kit PR like any other: before it's opened, do the rest of
  `CLAUDE.md`'s **Before opening a PR** too (`/code-review`, the other-skills search,
  the test plan), and watch `Kit checks` afterwards.
- Push and open the PR **only with the user's go-ahead**.

## 6. Close the loop

- Once the harvest PR is open, run `scripts/harvest-scan.sh --mark-harvested`. That
  saves the branch tips from **this harvest's scan** as reviewed. If you rescanned after
  reading, so new commits may have landed, rescan and review those first.
- Tell the user, per source repo, the new status of every Kit candidates line this
  harvest decided, by ID: `covered kit#<this PR>`, `deferred`, or `declined`, with the
  reason for each declined line and, for each deferred one, what it waits on and its
  review date. No open line is left without one of the three. Name lines in the older format by date and first
  words, not by a number: they get IDs when the report is applied, from the highest
  `KC-` at that time, so a lesson added in between can't take the same number. The
  repo applies the report once this PR merges, with `kit-dev:project-profile`'s
  **Apply a harvest report** (if it's enabled). Also tell them:
  - which local skills the kit duplicates or took (the scan's `⚠` lines), to delete there
  - anything you brought over that's still unmerged in that repo

  Don't edit the source repos yourself unless the user asks, and then do it on a branch
  in that repo.
- **Write the same decisions down for each source**, in the gitignored
  `.harvest-state/<repo id>.decisions` (the repo id is the file name `harvest-scan.sh`
  uses for that repo's `.tips`). One line per decided line, TAB-separated:
  `<KC-n, or the date of an older line> <TAB> <covered kit#<PR> | deferred | declined>
  <TAB> <words from the line> <TAB> <one-line summary, for a covered line>`. Words are
  required for an older line (they find it) and worth adding for an ID (they check
  it's still the same line). Write `covered` without a number if the PR isn't open
  yet, and pass `--pr` later. The format is in `scripts/harvest-cleanup.sh`'s header.
  **The first time for a repo**, also record the older lines earlier harvests already
  decided (search the kit's git log for their lessons): the cleanup gives every
  undecided older line `[open]`, and an `[open]` line is sorted again at every
  harvest.
- **Once the PR merges**, run `scripts/harvest-cleanup.sh` (with `--pr <n>` if needed).
  It writes a patch per source repo to `.harvest-state/` that applies those
  decisions in the repo's `.claude/kit-candidates.md`, gives older lines IDs, moves
  any candidates still in the profile into that file (creating it from
  `kit-candidates-template.md` if needed), and adds the template lines the profile
  lacks, checked against that repo's default branch. A source with no decisions
  still gets a patch if its profile has the old section, or its file's format
  comment isn't the template's: neither needs a harvest (that patch gives older
  lines no ID, since only decisions say which of them aren't open). **A patch that
  moves the section is applied only once that repo's `kit-dev` is 1.0.0 or later**
  (`scripts/sync-installs.sh`): an older `wrap-up` there would put the section back. It never changes the repo's files (it
  fetches, as the scan does). The patch's first line names the commit it was made
  against: if the repo's default branch has moved on by the time it's applied, run
  the cleanup again for a fresh one. Give the user each patch's path: they apply it there, on a branch (`git -C <repo> apply
  <patch>`), or hand it to a session in that repo. A decision it couldn't apply (the
  line changed since the harvest) is reported: settle it by hand. After the repo
  merges its patch, run the cleanup again and delete a decisions file it calls spent.

## Report

End with a table the user can check against the source repos. This goes in chat
only, never in this repo:

| Source | File @ commit | Lesson | Kit change (or skip reason) |
|---|---|---|---|
