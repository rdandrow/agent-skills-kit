---
name: kit-pr-audit
description: Audit an open pull request in this repo from a session that didn't write it, by re-deriving what its test plan claims instead of reading the diff again. It runs the checks on a clean copy of the PR head, matches the eval stamps and review rounds to the final commit, tests each fact the diff states, and reports findings by severity without changing the PR. Use when asked to "audit this PR", "audit kit#N", "double-check that PR before I merge", or to check another session's PR.
---

A PR here arrives with a test plan written by the session that did the work.
`/code-review` reads the diff; this reads the **claims**: each line of the test plan,
and each fact the diff states, is run again from a clean copy by a session with none
of the author's context. The first audit (kit#72) found no bug in the diff's code. It
found a false sentence in the last commit, added after the last review round, and a
plan that leaned on a split only the PR body defined.

Two rules hold throughout:

- **The PR is read-only until the user says otherwise.** No push, no comment, no
  edit. Findings go to the user. `/code-review` stays at the level CLAUDE.md gives,
  never `max` or `ultra` unless the user asks.
- **Never work in another session's checkout.** `git worktree list` shows them; the
  author's may have uncommitted work, and the main checkout may be in use too. Use
  a worktree of your own in this session's scratchpad directory (`<scratch>` below).

## 1. Get the PR without touching anyone's checkout

```sh
git fetch origin
gh pr view <n> --json title,body,baseRefName,headRefName,headRefOid,commits,files,statusCheckRollup
git fetch origin pull/<n>/head
git rev-parse FETCH_HEAD        # must equal headRefOid: if not, the PR moved; view it again
git worktree add --detach <scratch>/wt-<n> <headRefOid>
git diff origin/<baseRefName>...<headRefOid> > <scratch>/pr-<n>.diff
```

Below, `<head>` is that commit id and `<base>` is `origin/<baseRefName>`: the parent
branch for a stacked PR, not `main`, or the audit covers the parent's work as this
PR's. No local branch is made: branches are shared by every worktree of the clone,
and another session may be auditing the same PR. Set the worktree up as the
profile's **Run → Worktree setup** line says. Read the whole diff and the whole body
before checking anything.

## 2. List the claims

One line each, with how it will be checked:

- every sentence of the test plan that says something was run, passed, agreed, or
  was covered
- every sentence the diff adds to a file agents follow (a skill, CLAUDE.md, the
  profile, the plan) that states a fact about a script or a tool: "X fails without
  Y", "Z reads the file from W"

## 3. Check each one again

| The PR says | Check |
|---|---|
| `check.sh` passes | Run it in the worktree, in the background (it takes minutes). It also covers versions, changelog entries, and budgets |
| CI is green | `statusCheckRollup` shows `Kit checks` passed, on a run for `<head>` |
| No consuming repo is named | `scripts/scan-terms.sh` on each of these, saved to a file: the diff, the body, and `git log -p --format='%an %ae %cn %ce%n%B' <base>..<head>` (every commit's message, identities, and added lines: a name one commit adds and a later one removes is still published). Pipe the title and `headRefName` to it with `-` |
| The evals passed and are stamped | The command below. Stamps exist only in the clone that ran the evals: for a PR built on another machine, say it can't be checked here. A bump of the pinned CLI needs every suite whatever the command prints (the profile's **Dependencies** section) |
| "Checked against the tool" | Run the comparison again and widen it: inputs the author didn't list, and the **value** the tool returns, not only whether it accepts the input (Ruby parses `true` and `~`, as something other than text) |
| prove.sh killed every break | Each new case has a break in the table. Run one again only when a case looks unable to fail: each costs about two minutes |
| A changelog entry | It names everything in the diff that changes what a consuming repo's agent reads |
| A review finding was fixed | Pick the ones that changed behavior and check the fix is in `<head>` |
| A fact the diff states | Put the repo in the state the sentence describes and run the thing. (kit#72's profile said `check.sh` fails in a worktree without a copied `.forbidden-terms`; it passed) |

```sh
bash -c '. scripts/lib/eval-stamp.sh; d=$(eval_stamp_dir); h=<head>; b=$(git merge-base <base> $h)
for s in $(eval_suites $h); do
  id=$(eval_content_id $h "$s")
  [ "$id" = "$(eval_content_id $b "$s")" ] && { echo "$s: unchanged"; continue; }
  m=$(grep -h "^$id " "$d/$s") && echo "$s: stamped ${m#* }" || echo "$s: NO STAMP for the head"
done'
```

It compares with where the branch left its base, as the pre-push hook does. Run it
under `bash` as written: sourced into zsh, the library returned an empty id for the
cross-plugin suite.

## 4. Which commits did each review cover?

`git log --format='%h %ci %s' <base>..<head>`, beside the test plan's review rounds,
consistency check, trial run, and eval runs. For each, find the commit it ended at.
Every commit after it is uncovered: list what it touches. A script change or a new
fact in an uncovered commit is a finding by itself, whatever the commit turns out to
hold. The rules these rest on: CLAUDE.md's **Before opening a PR** puts the
consistency check after the review, on the diff with its fixes; `kit-skill-review`
puts the trial run after the last change to behavior, unless the PR says which
sentences came later. The commit that fixes the last round's findings is always
uncovered: say so, and say whether it changes a script.

## 5. The plan and the body tell one story

When the diff touches `docs/plans/`, go through `kit-plan-review` section 4, then:

- Numbers stated twice agree: counts, rounds, versions, file names, in the plan,
  the changelogs, and the body.
- Nothing a later session needs is in the body alone. A split into several PRs, a
  decision, or what a later PR will hold belongs in the plan: the body isn't read
  again.
- No line of the body is stale (a warning it says is outstanding that a later
  commit cleared, "all stamped" above a paragraph that says one isn't).

## 6. Report, then stop

List what held up first, so the user knows what was checked, and what couldn't be
checked. Then one row per finding: severity, what's wrong, the command that showed
it and what it printed, and the fix.

- **High:** merging would send something wrong to consuming repos, publish a name,
  or a required check didn't really pass.
- **Medium:** a false sentence in a file agents follow, a required step not done on
  the final commit, a plan a later session can't follow.
- **Low:** a gap nothing realistic reaches, wording, numbers that disagree.

Verify each finding yourself before it goes in the report: a sub-agent's is a lead.
Then stop. Fixing is the user's call.

## 7. Clean up what you made

`git worktree remove --force <scratch>/wt-<n>`, and the same for any worktree the
fix section below had you add, then `git branch -D audit-<n>-fixes` once it's
pushed. Nothing else: no `git worktree prune`, which also drops other sessions'
entries, and no other worktree or branch, stale or not.

## If the user says to fix the findings

- The PR's branch is usually checked out in the author's worktree, and git won't
  check it out twice. Make your own:
  `git worktree add -b audit-<n>-fixes <scratch>/wt-<n>-fixes origin/<headRefName>`.
- The fix commits get CLAUDE.md's **Before opening a PR** in full: the checklists,
  the map, cases and `prove.sh` for a script change, `/code-review`, and the
  consistency check on the final diff. Which eval suites a change needs is in
  CLAUDE.md's **Releasing**: tell the user the cost before running one.
- An eval case that fails there isn't run again in the hope of green. Measure it:
  `scripts/run-evals.sh <plugin> -- --case '<case>' --runs 20` (the banner still
  says 3 runs; about $1.60 for a judged case; a narrowed run leaves no stamp), in
  the fixes worktree and in a worktree of the PR head from before the fixes. Equal
  rates mean the fix didn't cause it; a run on `<base>` too says whether the PR did
  (a case the PR adds has no such run). Read the failed traces for what the failing
  runs share before blaming the judge: on kit#72 all five had skipped the same
  instruction. Run them one after another: each reports the other's scratch
  directories as left behind. The stamp still takes a full passing run, once the
  cause is settled.
- **Ask before the push and before the body edit**, as for any push here: say what
  goes where (`git push origin audit-<n>-fixes:<headRefName>`), and tell the user
  the author's worktree will be behind the remote. For the body, start from the one
  the PR has now (`gh pr view <n> --json body -q .body > <file>`), add what the
  audit found and how each finding was resolved, scan the file with
  `scripts/scan-terms.sh`, then `gh pr edit <n> --body-file <file>`.
- A fault of a kind the checklists don't list goes into the matching one
  (`kit-skill-review`, `kit-script-review`, `kit-plan-review`) in the same commits.
