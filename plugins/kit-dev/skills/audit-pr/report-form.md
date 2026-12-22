# The audit report's form (`audit-pr` section 7)

Every report has these headings and this table, in chat and in the PR comment
alike. Keep the table's column names, and write the words shown in backticks below
exactly as they are: reports in one form can be counted side by side, across PRs
and repos, and a kind that keeps coming back is a check to move before the PR.

```
## Audit report: <branch> at <short sha> (<date>)

**Findings** (<n>)

| # | Severity | Kind | Commit | Shown by | Resolution |
|---|---|---|---|---|---|
| 1 | medium | `false-claim` | PR body | `probe` | proposed: fix |
| 2 | low | `hostile-input` | `3f2a9c1`, not reviewed | `test` | proposed: follow-up |

**1.** <what's wrong; the command or probe, and what it printed; the fix proposed>
**2.** <the same for each row>

**Checked and held**: each lens and claim, and what was run or read for it.
**Not confirmed**: suspicions, with what was tried.
**Not checked**: lenses, gates, or claims skipped, and why.
**Outside the diff**: problems the branch didn't cause, each with a follow-up (uncounted).
```

With no finding, write `**Findings** (0)` and no table. Don't write "no issues
found": **Checked and held** says what was checked.

## The columns

- **#:** the finding's number. The paragraph under the table with the same number
  holds the detail; a row is never the whole finding.
- **Severity:** `high`, `medium`, or `low` (below).
- **Kind:** one of the eight below.
- **Commit:** the commit of `<base>..<head>` that added the faulty line
  (`git log --format=%h -S'<the text>' <base>..<head> -- <file>`, or `git blame`),
  then `reviewed` or `not reviewed`: whether a review round read that commit
  (section 5's list). `PR body` for a claim that's only in the body or the test
  plan, and `not in the diff` for a line the branch should have changed and didn't.
- **Shown by:** how you made it happen (section 6): `probe` (a scratch script or a
  command), `test` (a failing test), `browser` (the running app), `tool docs` (the
  tool's own help, docs, or source contradicts it), or `read only` (read, not
  reproduced). `read only` is the weakest, and should be the fewest rows.
- **Resolution:** before the user has answered, what you propose: `proposed: fix`,
  `proposed: leave`, or `proposed: follow-up`. In the report that's posted, what
  happened: `fixed <short sha>`, `left`, or `follow-up`, and `not fixed` for one
  that went back to the user (section 8).

## The kinds

One per finding: what the finding is, not where it was. Whether a review had read
its commit is the **Commit** column's job. When two kinds fit, take the one nearer
the top of this table: a body that says "all killed" over a test that can't fail is
`weak-test`, and "CI is green" over a cancelled job is `ci-not-run`.

| Kind | The finding is |
|---|---|
| `tool-fact` | A fact the diff states about an outside tool, a platform, or a library that the tool contradicts |
| `hostile-input` | Wrong output on input the tests don't share: an encoded value, markup, a long or cut-off text, text shaped like the code's own markers |
| `stale-elsewhere` | A rule, count, or doc the diff fixed in one place of several, or a sentence outside the diff that the diff made false |
| `weak-test` | A test, or a mutation the author listed, that passes with the behavior removed |
| `ci-not-run` | A check that was cancelled, failed, or never ran on `<head>` (not one its own condition skips on every PR: section 4's "CI is green" row), while the PR says CI passed or that it wasn't watched |
| `false-claim` | A sentence in the PR body or its test plan that isn't so, and that no kind above covers: a count, a step said to be done, a cause given as known |
| `unreviewed-commit` | A code change or a new stated fact in a commit a review round, the trial, or a run should have covered and didn't (for a missing round, not one the PR lists as unread after a stop `work-step` step 6 allows), when the finding is only that (section 5); a defect found there, listed or not, takes its own kind |
| `other` | None of these. Say in its paragraph what kind it is: a second `other` of the same sort is a lens to add |

## The severities

- **High:** merging would ship a bug users meet, leak something, or a required check
  didn't really pass.
- **Medium:** a path no test takes that's wrong, a false sentence in a file people or
  agents follow, a required step not done on the final commit.
- **Low:** a gap nothing realistic reaches, wording, numbers that disagree.

Every line of the report says how it's known, under the other headings too:
"reproduced in the browser", "probe script", "read only".
