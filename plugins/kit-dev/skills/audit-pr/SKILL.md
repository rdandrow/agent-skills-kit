---
name: audit-pr
description: Audit a pull request or branch that another session or person wrote, as a second read for what its own review missed, with its test plan's claims checked again on a clean copy and findings counted once reproduced. Use when asked to "audit this PR" or "this branch", "double-check this PR before I merge", or to check another agent's work.
---

Read `.claude/project-profile.md` first: **Audit** (gates, the lenses this repo has
added, its probes, whether the report stays off the PR), **Test** (the baseline), **Plan** (the conventions skill), **Branching**
(base branch, **Audit fixes**), **CI** (required checks), and **Run** (worktree
setup, and how to start the app for a check in the browser). If the profile has no
**Audit** section, go on without it and say so in the report; use the
`project-profile` skill to add it afterwards, or ask the user. If the profile is
missing, use that skill first.

An audit is a second read by a session that didn't write the code. `/code-review` and
the author's tests read what the author thought to check; the audit looks where
that's weakest, reruns what the PR claims, and counts a finding once reproduced. In
one repo an audit with nothing to go on skipped both e2e suites without saying so;
in another, the first audit found a false sentence added after the last review.

Rules that hold throughout:

- **The PR is read-only until the user has answered the report's decisions**
  (section 7): no push, no comment before that, and no body edit ever. Nothing billed (a
  paid service, a model or eval run) without asking first, with its cost.
- **Never work in another session's checkout.** `git worktree list` shows them: the
  author's may have uncommitted work, and the main checkout may be in use. Use a
  worktree of your own in the scratchpad (or a `mktemp -d`, its path written into
  each command; `<scratch>` below).
- **A finding counts once you made it happen** (section 6); a sub-agent's is a lead.
- `/code-review` at `high` at most for a script or code change, never `max` or
  `ultra` unless the user asks.

## 1. Get the PR without touching anyone's checkout

`<remote>` is the one the PR targets (`git remote -v`; not always `origin`), and
`<owner/name>` its repo: pass it to every `gh` call, or `gh` may read a fork's PR of
the same number.

```sh
git fetch <remote>
gh pr view <n> --repo <owner/name> --json title,baseRefName,headRefName,headRefOid,isCrossRepository,commits,files,statusCheckRollup
gh pr view <n> --repo <owner/name> --json body,comments > <scratch>/pr-<n>-text.json   # not read yet
git fetch <remote> pull/<n>/head
git rev-parse FETCH_HEAD        # must equal headRefOid: if not, the PR moved; view it again
git worktree add --detach <scratch>/wt-<n> <headRefOid>
git diff <remote>/<baseRefName>...<headRefOid> > <scratch>/pr-<n>.diff
```

Below, `<head>` is that commit and `<base>` is `<remote>/<baseRefName>`: the parent
branch for a stacked PR, or the audit covers the parent's work as this PR's. For a
branch with no PR, skip the `gh` calls, the `pull/<n>/head` fetch, and its
comparison: `git fetch <remote> <branch>`, `<head>` is the commit
`<remote>/<branch>` names, `<base>` the profile's **Base branch** on the remote, the
branch's name is `<headRefName>` (and, with each `/` made `-`, stands in for `<n>`),
the fork check in section 8 doesn't apply, and its claims are whatever description
the user points you to. Make no local branch: other worktrees share them, and
another session may be auditing the same PR. Set the worktree up as **Run →
Worktree setup** says.

Read the earlier audit reports (comments, or in an older PR a part of the body), and
nothing else from the saved file yet. They say what was already checked:

```sh
jq -r '.comments[].body | select(test("(^|\n)[#* ]*Audit report"))' <scratch>/pr-<n>-text.json   # a report under a line of other text too
jq -r .body <scratch>/pr-<n>-text.json | awk '/^#+ *Audit report/{p=1; print; next} p && /^## /{p=0} p'
```
 **Don't read the rest of the body or the author's review notes until
section 4**: an auditor handed conclusions tends to confirm them.

## 2. Read the diff

Load the conventions skill **Plan → Conventions skill** names, and any the repo's
`CLAUDE.md` lists for the areas the diff touches: they say what the code is meant to
do, and record the traps met before. Then read the whole diff yourself, source before
tests. Delegate only side questions (`kit-agents:delegate`, if it's enabled): the
read is the audit.

## 3. Look through each lens

Go through all of these, then each line of **Audit → Lenses**. For each, write down
what you checked, even when it held: that's half the report.

1. **Paths no test takes.** List what a person can now do (each button, menu item,
   shortcut, command, endpoint, and each place it can be reached from) and find the
   test for each (`kit-agents:coverage-assessor`, if it's enabled). Run an untested
   one by hand.
2. **State that outlives its screen.** Whatever is kept outside a view (a message, a
   selection, a load on the way, a registered listener): what happens to it when the
   view changes, unmounts, or comes back? And what did a view register that's gone
   when another one needs it?
3. **Awaits.** For each `await` in an action: a second call before it resolves; state
   read before it, used after; what it does if the thing it acted on is gone.
4. **Seams between modules.** Where one module depends on the exact form of another's
   output (a format, an escape, an order, an id), feed the consumer the producer's
   edge cases, not only the samples the tests share.
5. **Claims about the platform.** A permission, a sandboxed API, how a browser, OS,
   or tool treats an input, a default: probe it, don't take the comment's word.
6. **No-ops and identity.** Actions that should change nothing; equality by content
   against equality by reference; work done on every key press against large data.
7. **Untrusted text.** Anything a person or a file supplies that's shown, exported,
   or matched by a pattern: long input, markup, text shaped like the app's own markers
   (load `kit-testing:review-tests`, if it's enabled, only to open `untrusted-input.md` at its base directory with Read, not by searching).
8. **The tests themselves.** Mutations of your own, one for each behavior the diff
   adds, chosen before you've seen the author's list: break the code (copy
   the file first and restore it from that copy, never with `git checkout -- <file>`; give a
   test a mutant may hang a time limit), run the test written for it, and report the count tried and each survivor by name (section 4's
   "Tests can fail" row sets them beside the author's list, and adds to them). Only
   for a diff that is mostly tests, or changes more than about 30 test files, also
   run `kit-testing:review-tests` in full mode (if it's enabled), in its Branch
   scope, sections 0 to 5 only: its section 6 commits fixes and edits the PR body,
   and here its findings go in the audit's report. Its automated mutation tool
   (Stryker and the like) runs only if the user asks. For any other diff the report says full mode wasn't run.
9. **Docs the diff made false.** "Only", "not yet", "the one place that" in comments,
   skills, the README, and the profile, near what the diff changed.
10. **The kind of code** (a parser, a record of a build, an image build, a control that
    replaces itself, set-up on import): open `lenses.md` with Read at `<this skill's base directory>/lenses.md`,
    not by searching: it isn't in the repo.

## 4. Check the PR's claims again

Now read the rest of the saved body and comments (the author's review notes among
them), and list, one line each with how you'll check it:

- every sentence that says something was run, passed, agreed, or covered
- every sentence the diff adds to a file people or agents follow (docs, skills, the
  profile) that states a fact about the code or a tool: "X fails without Y"

| The PR says | Check |
|---|---|
| The gates pass | Check what's on the gates' ports first (`run-locally` step 1): a server the author left up gets tested in place of the clean copy, and isn't yours to stop, so ask. Then run **Test → Baseline (all gates)** and **Audit → Gates** in the worktree. Name each gate you didn't run |
| CI is green | The required checks (**CI → Required checks**) passed on a run for `<head>`, not an earlier commit (`kit-ci:watch-pr-ci` step 1, if it's enabled). Every other job passed too, or is skipped by its own condition on every PR, or the PR names it as failed or not run (that skill's step 2): a job cancelled in the queue isn't green, required or not |
| Checked against the tool | Run the comparison again and widen it: inputs the author didn't list, and the value the tool returns, not only whether it accepts the input |
| A review finding was fixed | For the ones that changed behavior, find the fix in `<head>` |
| Tests can fail ("each rule has a test that fails without it", "45 mutations, 43 killed") | If the PR lists its mutations, set lens 8's beside them, and where one of yours repeats one of theirs, try another the list doesn't hold. With no list (the usual case), say the claim can't be checked line by line. Either way, mutate what the claim covers and lens 8 didn't, data files included, and report each survivor, with the "killed" line it contradicts where there is one |
| A fact the diff states | Put the repo in the state the sentence describes and run the thing. (One PR said a check fails in a fresh worktree without a copied file; it passed) |
| A changelog or release note | It names everything in the diff a user of it would notice |

## 5. Which commits did each review cover?

`git log --format='%h %ci %s' <base>..<head>`, beside what the test plan says was
reviewed, trialled, or run. For each, find the commit it ended at: every commit after
it is uncovered, so list what each touches. A code change or a new stated fact in an
uncovered commit is a finding by itself. One exception, for the review rounds alone: a
commit the PR lists as read by no round, after rounds that stopped as `work-step` step 6
allows (three rounds, or a last round whose fixes changed no code and no rule), you read
yourself, and its missing round is no finding; a trial or run it came after still counts. The commit that fixed a round's findings is
covered only when a later round read it (`work-step` step 6 asks for one, up to three
rounds): where none did, say so, and say what it changed.

## 6. Confirm before reporting

A finding is **confirmed** when you made it happen: a failing test, a scratch probe
that prints the wrong result, a command run in the state the PR describes, or the
running app (`run-locally`, and `kit-browser:browser-check` if it's enabled; its last
step's screenshot links go in the report, never into the PR body).

- Probe with the cheapest thing that can show it: a scratch script that imports the
  module (kept in `<scratch>`, not the repo), then a throwaway test, then the app.
  **Audit → Probes** says what this repo offers.
- A suspicion you couldn't reproduce is **not confirmed**: report what you tried; don't fix it.
- A probe that shows the code is right goes under **checked and held**.

## 7. Report, then stop

Mark any finding the author's review notes already had. Then write the report, to
the user, in the form `report-form.md` gives (open it with Read at
`<this skill's base directory>/report-form.md`, not by searching: it isn't in the
repo): its headings, one table row for each finding, the kinds, and the severities.
Open it each time, and don't write the table from memory: its words are fixed, so
that reports can be counted side by side.

**End with one list of decisions**: each finding with "fix", "leave", or "follow-up"
proposed; each billed run the fixing would start, with its cost; and the push and the
report's posting, named in full. Then stop: fixing waits for the user's answer.

**The report is posted unless the user says not to.** Left in chat, it's lost with
the session, and the next audit can't read it. **It goes in a new PR comment headed
"Audit report", never into the PR body**, whatever an older **Audit → Report** line
says: the body is the author's (a false sentence in it is named in the comment), and
a comment of its own shows that an independent audit came after the PR was opened. Post it from a file, in a command of its own:
`gh pr comment <n> --repo <owner/name> --body-file <file>` (section 8's CI comment
too). So the list says it will be posted once they answer, whichever way the findings
go. Their answer is the go-ahead for this post and its CI update, unless it says not
to post; it isn't one for a push (section 8). Say that the comment stops at no
prompt, even where the repo has ask rules.
With no fix to push, post once they answer and any run they approved has finished,
with CI on `<head>`, by section 4's row (if pending, section 8's last bullet); with fixes, section 8
says when. It stays in chat (the list says so) when the **Report** line says chat
only or asks for its own go-ahead (ask for it then), and for a branch with no PR.

## 8. If the user says to fix

- **Where:** **Branching → Audit fixes** says. "Report only": don't fix; tell the
  user the profile says so. Otherwise the fixes go on the audited PR's own branch
  (the default, also for `n/a` or no line), or on a branch of their own with a PR
  into it when the line says so.
- **Check the branch hasn't moved.** `git fetch <remote>`, then
  `git rev-parse <remote>/<headRefName>` must still be `<head>`: if the author pushed
  since, stop and tell the user (the audit covers an older commit). For a PR from a
  fork (`isCrossRepository` true), the branch isn't on `<remote>`: stop and ask
  where the fixes go.
- **A worktree of your own,** since the author's usually has the branch checked out:
  `git worktree add --no-track -b audit-<n>-fixes <scratch>/wt-<n>-fixes <head>`. If the
  name is taken, another session is fixing this PR: stop and tell the user.
- **Test first, one commit per finding:** the failing test, then the fix, then
  reproduce again the way you confirmed it. The message says what was wrong and how
  it showed. A finding that needs a product decision, changes a data model, or
  belongs to later work goes back to the user as **not fixed**, with the choice.
- **Feed each finding back** where the next author reads it, in a commit before the
  review below, so it goes out with the one push (written after it, it's lost with
  the worktree): a trap in the
  conventions skill for that area; a kind of bug no lens above led to, as a line in
  **Audit → Lenses** with the finding behind it (or where that line says new ones go); and a lesson for any repo, as a Kit
  candidate (`wrap-up` step 3's table; its "commit only with the go-ahead" is met
  by the user's "fix", and the push still waits for its own).
- **Review the fixes** as `work-step` step 6 does, as `<head>...audit-<n>-fixes` (they're
  in another worktree: name the branch, not `HEAD`): this audit's own code. That
  step's later rounds apply too: a round's fix commits get the next one, three
  rounds at most, and the report lists each commit no round read.
- **Run the gates** (section 4's first row) on the last commit, and read each result.
- **Push** as `work-step` step 7 says (the settings decide what the go-ahead is):
  first say what goes where (`git push <remote> audit-<n>-fixes:<headRefName>`, or
  `audit-<n>-fixes` itself for a branch of its own, then its PR into
  `<headRefName>`, opened as `work-step` step 7 says, but with that base) and that
  the author's worktree will be behind the remote.
- **Post the report right after the push, before waiting for CI** (as section 7
  says, which also says what keeps it in chat): the findings, how each was resolved, the fix
  commits (and any of them no round read), and "CI: pending on `<sha>`" ("CI: not watched" if it won't be): a
  session can end in the wait. **If the fixing stops before a push** (report only,
  a moved branch, a fork, a refused push, nothing fixed), post it as it stands,
  with why it stopped.
- **Watch CI** for the pushed commit on the branch it went to (`kit-ci:watch-pr-ci`,
  if it's enabled, with that commit and branch for `HEAD` and the local branch), or
  say it wasn't watched. Its re-push loop needs the user's go-ahead here, and the
  next bullet stands in for its body edit (leave the body as it is).
- **Then post CI's result (each job that didn't run to a pass named, as section 4's row counts them), its commit, and any commit pushed since,** in a second short
  comment headed "Audit report: CI" (an edit of the first can replace the whole report).

## 9. Clean up what you made

`git worktree remove --force` each worktree you added, `git branch -D
audit-<n>-fixes` once it's pushed, and the scratch files and directories your probes
left. Nothing else: no `git worktree prune`, which also drops other sessions'
entries, and no other worktree or branch, stale or not. In your last message, say
what you removed.
