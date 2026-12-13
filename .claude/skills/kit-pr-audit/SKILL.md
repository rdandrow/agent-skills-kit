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
  the ref and worktree from step 1, in this session's scratchpad directory
  (`<scratch>` below).

## 1. Get the PR without touching anyone's checkout

```sh
git fetch origin
gh pr view <n> --json title,body,headRefName,headRefOid,commits,files,statusCheckRollup
git fetch origin pull/<n>/head:audit-<n>
git diff origin/main...audit-<n> > <scratch>/pr-<n>.diff
git worktree add --detach <scratch>/wt-<n> audit-<n>
```

Read the whole diff and the whole body before checking anything. The worktree needs
nothing copied in: `scan-terms.sh` reads the main clone's `.forbidden-terms` from a
linked worktree, and the eval stamps are in the shared git directory.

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
| `check.sh` passes | Run it in the worktree, in the background (it takes over two minutes). It also covers versions, changelog entries, and budgets |
| CI is green | `statusCheckRollup` shows `Kit checks` passed, and `headRefOid` is the commit the body names |
| No consuming repo is named | `scripts/scan-terms.sh` on the saved diff, on the body saved to a file, on the title (piped, with `-`), and on `git log origin/main..audit-<n> --format='%an %ae %cn %ce%n%B'` saved to a file |
| The evals passed and are stamped | The command below. A suite whose content is the same as `origin/main`'s needs no stamp. Stamps exist only in the clone that ran the evals: for a PR built on another machine, say it can't be checked here |
| "Checked against the tool" | Run the comparison again and widen it: inputs the author didn't list, and the **value** the tool returns, not only whether it accepts the input (Ruby parses `true` and `~`, as something other than text) |
| prove.sh killed every break | Each new case has a break in the table. Run one again only when a case looks unable to fail: each costs about two minutes |
| A changelog entry | It names everything in the diff that changes what a consuming repo's agent reads |
| A fact the diff states | Put the repo in the state the sentence describes and run the thing. (kit#72's profile said `check.sh` fails in a worktree without a copied `.forbidden-terms`; it passed) |

```sh
bash -c '. scripts/lib/eval-stamp.sh; d=$(eval_stamp_dir)
for s in $(eval_suites audit-<n>); do
  id=$(eval_content_id audit-<n> "$s")
  [ "$id" = "$(eval_content_id origin/main "$s")" ] && { echo "$s: unchanged"; continue; }
  m=$(grep -h "^$id " "$d/$s") && echo "$s: $m" || echo "$s: NO STAMP for the head"
done'
```

Run it under `bash` as written: sourced into zsh, the library returned an empty id
for the cross-plugin suite and the check read as "no stamp".

## 4. Which commits did each review cover?

`git log --format='%h %ci %s' origin/main..audit-<n>`, beside the test plan's review
rounds, consistency check, trial run, and eval runs. For each, find the commit it
ended at. Every commit after it is unreviewed: list what it touches. A script change
or a new fact in an unreviewed commit is a finding by itself, whatever the commit
turns out to hold. CLAUDE.md asks for the consistency check after the review's fixes,
and for the trial run after the last change to behavior.

## 5. The plan and the body tell one story

When the diff touches `docs/plans/`, go through `kit-plan-review` section 4, then:

- Numbers stated twice agree: counts, rounds, versions, file names, in the plan,
  the changelogs, and the body.
- Nothing a later session needs is in the body alone. A split into several PRs, a
  decision, or what a later PR will hold belongs in the plan: the body isn't read
  again.
- No line of the body is stale (a warning it says is outstanding that a later
  commit cleared).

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

```sh
git worktree remove --force <scratch>/wt-<n>
git branch -D audit-<n>
git worktree prune
```

Only your own: leave every other worktree and branch alone, stale or not.

## If the user says to fix the findings

- The PR's branch is usually checked out in the author's worktree, and git won't
  check it out twice. Make your own:
  `git worktree add -b audit-<n>-fixes <scratch>/wt-<n>-fixes origin/<the PR's branch>`.
- The fix commits get CLAUDE.md's **Before opening a PR** in full: the checklists,
  the map, cases and `prove.sh` for a script change, `/code-review`, and the
  consistency check on the final diff. A change to a plugin's files needs that
  plugin's eval suite again: tell the user the cost before running it.
- An eval case that fails in that run isn't run again to get green. Measure it:
  `scripts/run-evals.sh <plugin> -- --case '<case>' --runs 20`, once in a worktree of
  the PR head and once in one of `origin/main` (about $1.60 each for a judged case;
  a narrowed run leaves no stamp). Equal rates mean the fix didn't cause it. Read
  the failed traces for what the failing runs share before blaming the judge: on
  kit#72 all five had skipped the same instruction. Don't start the two at once:
  each reports the other's scratch directories as left behind.
- Push with `git push origin audit-<n>-fixes:<the PR's branch>`, then update the
  body's test plan with what the audit found and how each finding was resolved.
  Tell the user the author's worktree is now behind the remote.
- A fault of a kind the checklists don't list goes into the matching one
  (`kit-skill-review`, `kit-script-review`, `kit-plan-review`) in the same commits.
