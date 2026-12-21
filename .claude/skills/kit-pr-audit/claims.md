# What a kit PR claims, and how to check it again (`kit-pr-audit` section 3)

One row for each thing a kit PR's test plan or diff says. The rows marked **script**
are what `scripts/audit-claims.sh <n>` runs; the rest are yours. `<head>` and `<base>`
are `audit-pr` section 1's. A finding of a kind no row checks gets a row here, in the
branch that fixes it.

| The PR says | Check |
|---|---|
| `check.sh` passes | Run it in the worktree, in the background (it takes minutes). It also covers versions, changelog entries, and budgets |
| CI is green | **script:** `Kit checks` passed on the checks GitHub holds for `<head>`, and every other check passed too (or is `Release tags`, skipped on every PR) (a cancelled run of a check that isn't required gives way to a newer run of it). A job that was cancelled, is still waiting, or failed gets a ✘, required or not: the body's CI line must name it, not say "green" (kit#75's macOS job was cancelled in the queue) |
| No consuming repo is named | **script:** `scripts/scan-terms.sh` on the diff, the body, the title and branch name, and every commit's message, identities, and added lines (a name one commit adds and a later one removes is still published) |
| The evals passed and are stamped | **script:** each suite is unchanged since the branch left its base, stamped for `<head>`, or has no stamp. Stamps exist only in the clone that ran the evals: for a PR built on another machine, say it can't be checked here. A bump of the pinned CLI needs every suite whatever it prints (the profile's **Dependencies** section) |
| "Checked against the tool" | Run the comparison again and widen it: inputs the author didn't list, and the **value** the tool returns, not only whether it accepts the input (Ruby parses `true` and `~`, as something other than text) |
| A suite isn't stamped, or a case failed | Read the kept trace (`failed-traces/` in the run's results directory, if it's on this machine), and list the case for measuring in section 6's decisions: a three-run suite hides a case that fails half its runs (kit#74's passed three of three, then 12 of 20) |
| The diff adds a "read this file" pointer to a step that has one | List the older pointer's case for measuring too: on kit#74 the new pointer, placed first, took it from 17 of 20 to 10 |
| prove.sh killed every break | Each new case has a break in the table, and every row says `killed` (prove.sh exits 0 with a `timed out` or `killed?` row too). Run one again only when a case looks unable to fail: each costs about two minutes over a whole test file, and seconds with the break's cases named (`scripts/tests/run.sh <file> --case '<glob>'`) |
| A changelog entry | It names everything in the diff that changes what a consuming repo's agent reads |
| The sentences changed after the trial | `git diff <the commit the trial ran on> <head>` on each skill it ran: every changed sentence that alters what the trialled request does is on the body's list (kit#75's left out two) |
| A script reads another run's log | Feed it real logs cut off partway (kit#82's drafted two as clean passes) |
| "Checked against the tool: by the cases" | Take the option out of the script and run its cases: one must fail (kit#90 named `--no-merges` and `--diff-merges=first-parent`; no case made a merge, and all 63 passed without either) |
| The diff changes what a script prints about a PR | Run the head's copy on this PR beside the base's and compare: the new output must show here (kit#90's new commit marks changed none of its own nine: the body's prose, which `kit-pr-prep` asks for, hid them) |
| A review finding was fixed | Pick the ones that changed behavior and check the fix is in `<head>`, then try it on the finding's other forms (kit#77's fixed doubled slashes in absolute `--touch` paths only; a relative one was still called free) |
| An eval case stands in for the trial run | Read the case's fixture and graders against `<base>`'s skill: if they pass there too, the case doesn't show the change (kit#85's fixture already asked for the new behavior). The trial is still owed (CLAUDE.md step 3 names nothing that replaces it). To prove the case, one narrowed run on a copy of the plugin with `<head>`'s case and `<base>`'s skill text, on section 6's list |
| A fact the diff states | Put the repo in the state the sentence describes and run the thing. (kit#72's profile said `check.sh` fails in a worktree without a copied `.forbidden-terms`; it passed) |
