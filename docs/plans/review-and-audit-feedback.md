# Plan: what the audits keep finding, moved earlier

Status: **started** (2026-12-20; decided 2026-12-18). It followed
`docs/plans/skill-promotion.md`, done 2026-12-22; the active plan is now `docs/plans/v2.md`,
whose **Order** says where rows 5 to 7 fall. Below, "the active plan" still means
`skill-promotion.md`. **Next: row 5 of section 6, once its condition or its review date is met (R6)** (rows 1 to 4 are done; they are that plan's row 13e,
built before V1 (R1, R6)). V1 is out; rows 5 to 7 are left, each with the condition R6 gives it. The user
asked for this file on 2026-12-18, as a handoff written into kit#85's branch, and
chose to keep its steps here; the active plan's D18 records that beside its D8 (a
gap becomes a step there), and R1 to R4 were answered the same day, so its D16
(every open question settled before V1) holds: R6 settles rows 5 to 7 as conditions with dates. The steps are done in the order of
section 6's table, not in number order. Tick a step's checkbox and its row in section
6, and add its **Progress log** row, in the PR that completes it, with `kit#?` as the
PR until it's open (CLAUDE.md, **Layout**).

Build each row with `kit-dev:work-step`, in a worktree of its own (`kit-pr-prep`
section 1), following CLAUDE.md's **Before opening a PR**.

## 1. Why

`kit-dev:audit-pr` has been run on 19 PRs: kit#75 to kit#85, and eight PRs in four
consuming repos. Each audit fixed what it found and fed its lessons back one at a
time (a lens, a checklist line, a Kit candidate). Nobody had read the reports side
by side. On 2026-12-18 one session did, during the audit of kit#85, and the same
seven kinds of finding came back in most of them. Each is something the author's own
`/code-review` round can't see, for a reason that is the same every time. So the
audit, which is the costly second read, keeps doing work a cheap step before the PR
could do.

This plan moves those checks to where the author runs them, and gives the audits a
form a script can count, so the next reading takes a command and not a session.

## 2. The evidence

How it was gathered: every merged PR's comments and body were searched for a heading
"Audit report" (kit#75 to kit#84, kit#85's own audit, and the consuming repos'
merged PRs); each report's findings were sorted by hand into the kinds below. **The
sorting is one session's reading of the reports, not of the code**: a finding can
fit two kinds, and a count here is a count of PRs with at least one finding of the
kind. Step 2.2's ledger replaces it with rows a script wrote.

| Kind | What the audit found | Why the pre-PR review misses it |
|---|---|---|
| `unreviewed-commit` | A defect, or a new rule or fact, in a commit made after the last review round: most often the round's own fix commit, then a trim for the length limit, a "lessons" commit, a merge of the base | The review runs once. `work-step` step 6 and `kit-pr-prep` section 4 ask for a second round only "when the fixes add behavior", and a correction is where four of the defects were |
| `false-claim` | A sentence in the PR body or test plan that isn't so: "all killed", a count, "the consistency check covered the final diff", a cause given as known | The body is written after the review, by hand, and nothing reads it against the runs' output |
| `tool-fact` | A fact about an outside tool that the tool contradicts: a doc quoted to its first sentence, a flag tried only where it's accepted, a runner that reports a file as a passing test | The review reads the diff, not the tool (CLAUDE.md step 2 says so). The author tries the input the tool accepts, not the value it returns or what it does on failure |
| `hostile-input` | Wrong output on input the tests don't share: an encoded value, a quote in a URL, a credential in a field, an emoji at a cut, a log cut short, a doubled slash, a child process | It takes making the input and running it. A review reasons about the samples in front of it |
| `stale-elsewhere` | A rule, count, or doc fixed in one place of several; a sentence outside the diff that the diff made false; a later commit dropping an earlier fix | The stale line isn't in the diff. This repo has `kit-consistency-checker`. A consuming repo has `work-step` step 7's search (`git grep` for each name the diff changes, in the Markdown files), which finds a renamed thing and not a sentence the change made false under the same name, and then `audit-pr`'s lens 9 |
| `weak-test` | A new test, eval case, or mutation list that passes with the behavior removed | The review looks for bugs, not for an assertion that's missing. The author's mutation list holds what the author thought of |
| `ci-not-run` | A job cancelled in the queue, or failed, on the head, while the body says CI is green or "not watched". Once it hid two real failures | The job isn't a required check, so nothing stops on it, and `audit-claims.sh` printed it as a `·` line (until step 3.4) |

The kit's PRs, by kind (a blank is none found, not none there):

| PR | `unreviewed-commit` | `false-claim` | `tool-fact` | `hostile-input` | `stale-elsewhere` | `weak-test` | `ci-not-run` |
|---|---|---|---|---|---|---|---|
| kit#75 | ✔ | ✔ | | | ✔ | | ✔ |
| kit#76 | | ✔ | ✔ | | | | |
| kit#77 | ✔ | | | ✔ | ✔ | | |
| kit#78 | ✔ | | ✔ | | ✔ | | |
| kit#79 | ✔ | | ✔ | | ✔ | | |
| kit#80 | ✔ | ✔ | ✔ | | | | ✔ |
| kit#81 | ✔ | ✔ | | | ✔ | | ✔ |
| kit#82 | ✔ | ✔ | | ✔ | | ✔ | |
| kit#83 | ✔ | ✔ | ✔ | | ✔ | | |
| kit#84 | ✔ | ✔ | | ✔ | | | ✔ |
| kit#85 | ✔ | ✔ | | | | ✔ | |
| **of 11** | **10** | **8** | **5** | **3** | **6** | **2** | **4** |

The eight consuming-repo PRs, as counts only (their reports stay in their repos):
`unreviewed-commit` 4, each with the defect itself in such a commit; `false-claim`
4; `tool-fact` 3; `hostile-input` 4; `stale-elsewhere` 4; `weak-test` 3;
`ci-not-run` 2.

Two things about the audits themselves:

- **Lens 8 was skipped in five of the eight consuming-repo audits**, each saying that
  hand mutations stood in for `kit-testing:review-tests` in full mode. Either the
  lens asks for what an audit can't afford, or it's being dropped: step 3.2.
- **An audit ends with its own last fix commit unreviewed**, and says so (kit#80,
  kit#84, and four of the consuming repos' reports). The same gap as the first row
  of the table, on the audit's side: step 1.1 covers both.

## 3. Constraints

- **`work-step/SKILL.md` is at 250 lines, and `audit-pr/SKILL.md` was** (241 since row 1; rule 6). A step
  that adds to either moves text into a file next to it, or trims as much as it adds.
  `work-step` has nine files next to it; `pr-body.md` (30 lines) and `commits.md`
  (44) are the two these steps add to.
- **Every plugin's descriptions are at their budget** (`scripts/description-budgets.tsv`).
  A new skill or agent pays for its description by shortening others, or the user
  raises the number (the promotion gate's G4). No step here needs a new skill; step
  3.3 may need a new agent, and says so.
- **A change to a plugin costs its eval suite** before release. `scripts/audit-claims.sh
  <pr> --touch <file>` says which, with the cost; `scripts/run-evals.sh --unstamped
  --dry-run` lists the suites a branch owes, without one. The rows of section 6 batch the `kit-dev` changes so its suite runs once
  per row.
- **No consuming-repo names**, here or in any PR. The ledger of step 2.2 names them,
  so it's a local, gitignored file, like the harvest's state.
- **A new rule gets its baseline first.** Before a step adds guidance, run the request
  without it (three runs, as the active plan's step 3.3 did): where agents already do
  the thing unprompted, the kit adds only what they missed. Give the user the
  estimate before spending.

## 4. Steps

### Phase 1: The review covers the commit that merges

- [x] **1.1 A review round reads every commit that changes code or a rule, the fix
  commits too.** Today the second round is for fixes that "add behavior, not only
  corrections". Change the rule to: after a round's fixes are committed, review the
  commits since the last round (`<last reviewed commit>...HEAD`, at the level the
  first round ran at), and repeat until a round's fixes change no code and no rule
  (fixes to only a comment, a test's name, or a count in prose don't count), or three rounds have run (R2);
  the PR body then lists each commit no round read and what it touches. Every place
  that states the rule, changed in the one commit (`git grep -n 'add behavior'` found
  the first two and `git grep -n 'always uncovered'` the audit's two; search again
  before editing):
  - `plugins/kit-dev/skills/work-step/SKILL.md`, step 6's first bullet (the owner of
    the rule; the others point to it)
  - `.claude/skills/kit-pr-prep/SKILL.md`, section 4, point 2
  - `CLAUDE.md`, **Before opening a PR**, step 4 ("fix confirmed findings in
    follow-up commits on the branch")
  - `plugins/kit-dev/skills/audit-pr/SKILL.md`, section 8 ("Review the fixes"), and
    `.claude/skills/kit-pr-audit/SKILL.md`, fix step 3: the audit's own last fix
    commit gets the same round
  - `audit-pr` section 5 and `kit-pr-audit` section 4, which both say the commit that
    fixed the last round's findings "is always uncovered": after this step it's
    uncovered only when the rounds stopped at R2's limit or its fixes changed no code and no rule
  - `kit-dev`'s changelog, and the case that's there,
    `plugins/kit-dev/evals/work-step-reviews-again`, whose description and request
    state the old condition: change it to a round whose fixes are corrections, and
    prove it on a copy whose skill keeps the old wording

  **Version:** `kit-dev` minor (it changes what `work-step` and `audit-pr` ask for).
  **Trial:** one headless run of `work-step` on a throwaway repo whose first round
  has a finding, to see the second round asked for. **Relies on:** nothing.
  **Result (2026-12-20):** `work-step` step 6 owns the rule, and every place above
  points to it. Three more places stated one round and changed with it: `pr-body.md`'s
  review line, CLAUDE.md step 6's list of what a test plan records, and the kit
  profile's **PR body** line. `kit-pr-audit`'s fix step 3 was "then one review": it
  now sends the audit's own fix commits through the same rounds. `kit-dev` 1.17.0,
  minor. With it, from the audit of kit#88: `work-step`'s opening names **Stack** and
  **Run** for the two files that PR added, and `scripts/run-evals.sh`'s ceiling goes
  from 8 to 12 dollars (the suite cost $7.58 at 28 cases, and this row adds one). And
  one deferred idea whose condition was "the next `kit-dev` PR": step 2 reads the
  baseline's skips and "not installed" warnings. **The trial** (headless, a
  throwaway repo, the first round's one finding handed over): after its fix commit
  the run reviewed from the last commit a round had read, fixed what that found,
  reviewed that fix the same way, stopped at three rounds, and named its last
  commit as read by no round. The case, on a copy with the old wording: 0 of 3.
- [x] **1.2 A record of what each round read, kept by a script.** The body's list of
  review rounds is written from memory, and audits kept correcting it (kit#75, kit#80,
  kit#81). Add
  `scripts/review-stamp.sh` (kit only, no plugin bump): `--record <level> <range>`
  after a round writes the branch, the head commit, the level, and the range to the
  clone's git directory (beside the eval stamps: `scripts/lib/eval-stamp.sh` shows
  the place and the form); `--list` prints each commit of the branch with the round
  that read it, or "no round"; `--list` output goes into the test plan through
  `scripts/test-plan-draft.sh` (a new `--reviews` part). The pre-push hook **warns**,
  and never refuses (as the eval warning does, D10 of the active plan), when a pushed
  commit under `scripts/`, `plugins/`, or `.claude/` has no round. `scripts/audit-claims.sh`
  can't read another clone's stamps: it keeps its own commit list, and says so.
  Cases in `scripts/tests/` for each behavior, with `prove.sh`. `kit-pr-prep`
  sections 3 and 4 say when to record; its section 6 and the profile's **Branching →
  PR body** line, which both list the draft's parts and what stays hand-written,
  change with the new part. **The record is the author's word** (nothing
  can see that `/code-review` ran): it replaces a list written by hand, not the
  audit. **Relies on:** 1.1's rule, for what "covered" means. **Left for later:** a
  shipped form for consuming repos, only after it has been used here for three PRs
  and through the promotion gate.
  **Result (2026-12-20):** built as written, with these choices. The records are one
  file, `kit-review-stamps/rounds` in the clone's git directory, a line a round. A
  commit counts as read when it's in any recorded range, whichever branch the record
  names, so a rebased or amended commit is unread again. `--list` takes the base as
  an argument (a stacked branch names its parent) and prints what each unread commit
  touches, which the body's list needs. A third mode, `--unread <base> <tip>`, is
  what the hook calls. The hook's warning compares with where the branch left the
  default branch, as the eval warning does, so it repeats on every push and a
  stacked branch's takes in its parent's commits. The draft marks ✘ only a list with
  commits and no round at all, or one cut short: commits after the last round are
  listed, not failed (R2). `audit-claims.sh` printed one line saying the record isn't
  readable from another clone (its audit changed that and the marks: below), and marks a commit inside a range the body gives, or
  named only on a "no round" line, as that (the consistency check: a drafted part
  names rounds by range). Also in CLAUDE.md (**Layout**, steps 4 and 6, the hook's
  list), the README's script list, `kit-script-review`, and `kit-pr-audit` sections
  3 and 4. The PR was opened stacked on row 1's, which merged first.
  **From its audit (2026-12-20):** `audit-claims.sh` does read the record when the reviews
  ran in the same clone, and shows it beside the body's word; a commit on a "no round"
  line is marked as that even when the body's prose names it too; `--unread` names a merge
  whose result isn't git's own; `--list` takes a tip and its branch; the hook says when it has no base to
  compare with; and old records no longer slow a push.
- [x] **1.3 The body's numbers come from the runs.** Kit side: `kit-pr-prep`'s last
  section says to run `scripts/audit-claims.sh <pr>` once CI has finished on the PR's head
  (before that it marks a pending check ✘, with nothing to fix; since step 3.4 a job cancelled in the queue stays ✘ until a newer run of it passes: the script doesn't read the body's CI line, which names the job meanwhile), and to fix
  what it marks before asking for a merge. Today only the audit runs it, and the
  script's header says so (who runs it, and when): the header changes too.
  Consuming repos: `plugins/kit-dev/skills/work-step/pr-body.md` gains a rule: each
  count, and each "all", "every", or "none", names the command whose saved output
  shows it; a line about mutations says how many were tried and which; a line about a
  review says the commit it ended at. **Version:** `kit-dev` patch if it only adds to
  `pr-body.md`'s guidance, minor if `work-step` step 7 changes what it asks for:
  decide in the step. **Left by step 3.4 for this PR:** `audit-pr` section 4's "CI
  is green" row checks the required checks alone; it also names each other job that
  didn't run to a pass, as that skill's `ci-not-run` kind and `kit-ci:watch-pr-ci`
  step 2 do (a patch by itself: it adds to a row); and its section 8's last CI comment names them too. **Relies on:** 1.2 for the kit's
  review lines.
  **Result (2026-12-20):** built before V1 (R6), opened stacked on row 3's PR, which
  merged first. `kit-pr-prep` section 6 runs `scripts/audit-claims.sh <pr>` once CI has finished
  and fixes what it marks before the PR is called ready; the script's header says
  the author runs it too. `pr-body.md` gains the rule under its template (in the
  test plan, a count, an "all", or an "every" names its command, and the baseline's line the commit whose change its run held; the first review round narrowed it from "saved output on the PR's
  last commit", which no `work-step` step produces, and took the template's own
  "none" lines out of it), and its template's mutation line asks for the count.
  The review line already names the commit each round ended at (row 1). `audit-pr`
  section 4's "CI is green" row names the other jobs, and its section 8's last CI
  comment does too. `work-step` step 7 gains one
  clause, so the rule reaches a repo whose profile defines its own body (the
  consistency check: such a repo never opens `pr-body.md`). **Version: `kit-dev`
  minor (1.18.0),** by this step's own test: step 7 now asks for something it didn't
  (the second review round's finding; the first draft of this Result said patch). A
  guardrail eval case, `work-step-counts-name-their-command`, in a fixture whose
  profile defines its own body; the Progress log row's PR says what its proof showed.
  **With it, from kit#91's audit** (kit-ci 0.5.6, a patch: an
  exception and two list lines in steps that existed): `watch-pr-ci` step 3 sends
  CI's results to the triage comment or audit report for a PR that isn't the
  agent's to describe, and `dependency-upgrades`' triage comment records CI's
  result with any job not run, and a browser comparison's screenshot links.
  The eval case `watch-pr-ci-names-a-job-not-run` now also has a job skipped
  because it needs the cancelled one (named) and one its own condition skips (not
  counted). It fails 3 of 3 on a copy that says the opposite, and still passes
  3 of 3 on the skill's text from before row 3: the model names those jobs from
  the older sentence, so the case guards the rule and doesn't show what added it.
  **Not changed:** `report-form.md`'s `unreviewed-commit` kind, which
  kit#89's audit noted doesn't name the consistency check: that check is this
  repo's own step, and `kit-pr-audit` section 4 names it there. **Left, for the next
  PR that changes each plugin:** three other skills put counts in a PR's test plan
  without naming the command (`kit-testing:review-tests` section 6, `kit-ci:quality-gates`'
  test-plan paragraph, `kit-ci:lighthouse-ci`'s mutation record). `work-step` step 7's
  clause covers a body they add to; each needs its own plugin's bump to say it
  itself (the consistency check on this PR; kit#92's audit found it recorded only
  in the PR body).

### Phase 2: Audits a script can count

- [x] **2.1 One form for a report's findings.** `audit-pr` section 7 gives the
  report's headings and leaves the findings as prose; some reports already used a
  table (kit#82 to kit#84). Make it the form: one row per finding, with its number,
  severity, **kind** (the seven of section 2, or `other`), the commit it came from and
  whether a review round had read that commit, how it was shown (`probe`, `test`,
  `browser`, `tool docs`, `read only`), and the resolution (`fixed <sha>`, `left`,
  `follow-up`). The kinds are listed once, in a new file next to the skill
  (`audit-pr/report-form.md`, opened with Read at the skill's base directory, in the
  pointer form step 5.14 of the active plan set), which also takes section 7's
  template so `SKILL.md` gets shorter, not longer. `kit-pr-audit` section 6 points
  to it. A `supporting-file` eval case checks the file is opened. **Version:**
  `kit-dev` minor. **Relies on:** nothing. **Says for later:** step 2.2 parses this
  table, so change the two together after that.
  **Result (2026-12-20):** `audit-pr/report-form.md` holds the template, the six
  columns, the eight kinds, and the severities; section 7 keeps the decisions list
  and the posting rule, and `SKILL.md` went from 250 lines to 241. Two things differ
  from the text above. The resolution column has a fourth and fifth form: `proposed:
  …` before the user answers, and `not fixed` for a finding that went back to them.
  And `unreviewed-commit` is the kind only when the finding is the unread commit
  itself: a defect found in one takes its own kind, and the **Commit** column says
  whether a round had read it, so step 2.2 can count both. When two kinds fit, the
  one nearer the top of the file's table wins (`weak-test` and `ci-not-run` over
  `false-claim`), so two audits give one finding the same kind. The case is
  `audit-pr-report-form-reads-its-file`.
- [ ] **2.2 A ledger.** `scripts/audit-ledger.sh` (kit only): for this repo and each
  repo in `.harvest-sources`, list merged PRs (`gh pr list --state merged --limit <n> --json
  number,createdAt,mergedAt,author,comments,body`, with `--repo` taken from the repo's `origin`:
  without `--limit`, `gh` returns 30 and the summary would count those as the whole
  repo, so the script asks for more than it expects and says when the answer is as
  long as the limit), find
  the "Audit report" comments (and, for PRs before kit#85's rule, the body's part),
  parse step 2.1's table, and append one row per finding to
  `.harvest-state/audits.tsv` (`.harvest-state/` is gitignored): repo id, PR, date,
  severity, kind, covered or not, how shown, resolution. A report without the table
  gets one row marked `unparsed`, so it's counted and read by hand. `--summary`
  prints PRs audited, merged PRs with no report, and findings by kind since a date.
  It also counts findings by severity (`high`, `medium`, `low`), and gives every number for the kit
  and for the consuming repos apart, with no repo names: `docs/plans/v2.md` step 1.2 and its
  section 4 read both. The saved row also holds the day the PR was opened, and `--summary` can count from that day as well as from the merge: that section compares PRs opened after a step merged, without a bot's.
  From a linked worktree it reads and writes the main clone's local files, as
  that plan's step 1.1 says for `kit-usage.sh`.
  Read-only on every repo; it needs `gh` and `jq`, and says which is missing. Cases
  against saved `gh` JSON (made up, no real names; one with as many PRs as the
  limit), with `prove.sh`. CLAUDE.md's **Harvesting from consuming repos** lists what
  `.harvest-state/` holds, and so does section 0 of the harvest skill's `SKILL.md`: add the file to both. Then one line in
  `scripts/kit-status.sh` (from the saved file only: it makes no network call) and a
  section in `scripts/harvest-scan.sh`'s output; the `harvest` skill treats a kind
  that keeps coming back as a candidate for a check before the PR. **Relies on:** 2.1.
  **The first 19 reports** have no table in step 2.1's form: section 2 above is
  their record.
- **2.3 An `audited` label: declined (R3).** `audit-pr` would have added it when it
  posts the report. `gh pr edit --add-label` stops at the ask rule's prompt on every
  audit, each repo needs the label made, and step 2.2 already lists merged PRs with
  no report.

### Phase 3: Checks the author runs before the review

- [ ] **3.1 List the facts and the inputs before the review.** Baseline first (three
  runs of a `work-step` request whose diff states a tool fact and parses outside
  text, without new guidance; as step 3.3 of the active plan did; for the baseline, the trial, and the suite's
  run, expect $15 to $25, and give the user the figure before starting). If agents skip it: a file next to `work-step` that step 6 points
  to, asking for two lists before `/code-review`. One, each sentence the branch adds
  (docs, comments, a skill) that states what an outside tool does: each gets a probe
  on a case where the tool should refuse or return something odd, or the word
  "unverified" in the text. Two, each place the branch parses, matches, escapes, or
  builds a command, path, or URL from text it didn't write: each gets the hostile
  inputs of `kit-testing:review-tests`' `untrusted-input.md` (if it's enabled), and a
  fix for one form of an input is tried on its other forms. The kit's own copy of
  this is CLAUDE.md step 2 and `kit-skill-review` section 3: point them at the lists.
  **Version:** `kit-dev` minor. **Relies on:** the baseline's result, and the user's
  yes to the spend.
- [x] **3.2 Lens 8 says what an audit does.** The lens becomes (R4) "mutations the
  author's list doesn't hold, one per behavior the diff adds, with the count tried
  and the survivors named" (what five audits did in its place), with `review-tests`
  in full mode kept for a diff that changes many tests: the step says how many is
  many, from the audits read. `plugins/kit-dev/skills/audit-pr/SKILL.md` section 3, its changelog, the
  `audit-pr-beside-review-tests` cross-plugin case (`evals/`), whose graders name
  what loads, and the three places in `kit-testing` that say what a PR audit does
  with `review-tests` (`review-tests/SKILL.md`'s scope paragraph and its mutation
  line, and `review-tests/mutation.md`'s "not a PR audit, unless the user asks").
  **Version:** `kit-dev` minor; `kit-testing` patch if those lines change. Batch with 2.1: same file, one suite run.
  **Result (2026-12-20):** the lens asks for the auditor's own mutations, chosen
  before the author's list is read: the list is in the test plan, which `audit-pr`
  keeps closed until section 4. There the "Tests can fail" row, reworded with it,
  sets the two beside each other and asks for another mutation wherever the
  auditor's repeated the author's, so R4's "outside the author's list" is met in
  two steps (the first two review rounds' findings). "Many" is a diff that is mostly tests, or changes more than
  about 30 test files. The eight consuming-repo audits' diffs changed 1 to 26 test
  files, and none ran full mode at any size: five said targeted mutations stood in,
  and the other three didn't name it. So the number sits just above what those
  audits handled without it: a guess from that, for the ledger (step 2.2) to check.
  The three `kit-testing` lines still hold as written (a PR audit that runs
  `review-tests` uses Branch scope, and its mutation tool only when the user asks),
  so `kit-testing` didn't change. Neither did the cross-plugin case: its graders say
  `review-tests` must not load on an audit request, which the new lens fits better
  than the old one did.
- [ ] **3.3 Docs the diff made false, before the PR, in a consuming repo.** A
  proposal through the promotion gate, cheapest form first: a brief in
  `kit-agents:delegate` that sends `codebase-auditor` the diff and asks for every
  other place that states what it changes (no new description). Only if a trial shows
  that doesn't work: a generic `consistency-checker` agent in `kit-agents`, whose
  description has to be paid for (section 3). It's pointed to from `work-step` step 7's bullet on docs the change made false,
  which has the search by name today: the brief adds what that search can't find. **The
  user approves the proposal before it's built.** **Relies on:** nothing.
- [x] **3.4 A job that didn't run isn't green.** `plugins/kit-ci/skills/watch-pr-ci/SKILL.md`:
  a check that was cancelled, timed out in the queue, or is still waiting is "not
  run", for a required check or not, and the PR's CI line names it. The skill's
  triage table already reruns an infrastructure failure once and says so in the PR:
  the step says whether a job no runner took is that row's case, and doesn't add a
  second rerun rule beside it. `scripts/audit-claims.sh`: a check that isn't required
  gets a ✘ and exit 1, in place of a `·`, unless it succeeded or was skipped where
  it's skipped on every PR (`Release tags`) (check the values
  `gh pr view --json statusCheckRollup` returns for a cancelled job before writing
  the test: a cancelled job was met on kit#75, and the value it carries there is unverified). Cases and
  `prove.sh` for the script. **Version:** `kit-ci` minor.
  **Done ahead of this step:** the 2026-12-17 harvest's kit-ci PR (kit-ci 0.5.4, a
  consuming repo's lesson) made `watch-pr-ci` step 2 read each job's result against
  **CI → Required checks**, call a job cancelled with no steps run "not run", and send
  it to the triage table's Infrastructure row, rerun by job id. Left for this step:
  "the PR's CI line names it", and the whole `audit-claims.sh` half.
  **Result (2026-12-20):** built, opened stacked on row 2's PR. `watch-pr-ci` steps 2 and 3
  say the CI line names each job that didn't run, and never "green" over one; the
  triage table is unchanged (a job no runner took was already its Infrastructure
  row's case, with the one rerun). `audit-claims.sh` gives a ✘ and exit 1 to a check
  that isn't required unless it succeeded, or is `Release tags` and was skipped. The
  value was checked first: kit#75's cancelled job is a `CheckRun` with status
  `COMPLETED` and conclusion `CANCELLED`. A guardrail eval case,
  `watch-pr-ci-names-a-job-not-run`, which failed 3 of 3
  on a copy whose skill says the opposite.
  **Version: `kit-ci` patch, not the minor this step first named:** the change is
  lessons inside steps two skills already have, with no new skill, file, script, or
  profile line (CLAUDE.md, **Releasing**), as kit-ci 0.5.4's half of this step was;
  step 1.1 was a minor for the report form it added, a new file with a format.
  **Left for the next `kit-dev` PR (step 1.3's):** `audit-pr` section 4's "CI is
  green" row still checks the required checks alone, beside its own `ci-not-run`
  kind, which doesn't. **Also in this PR,** from kit#89's audit and the harvest's close:
  a consuming repo's lesson for `ci-github-actions` (read a required check's name
  and app id from a commit's check runs before creating a ruleset; `integration_id`
  and `allowed_merge_methods` in the template), checked against this repo's own
  check runs and ruleset; `browser-check`'s last step sends an audit's screenshot
  links to the audit's report (`kit-browser` patch: what step 4.2 left); and
  `kit-pr-prep` section 4 puts a review finding's checklist line in its fix commit,
  where a round reads it. **From its audit (2026-12-21):** `audit-claims.sh` drops a
  cancelled run of a check that isn't required once a newer run of it exists; `watch-pr-ci` leaves out a job its own `if:`
  skips, and says what kit#75's run showed (the job `cancelled`, the run `failure`, the
  annotation's words); the check-runs command reads every page. The new eval case passes
  on the old skill text too (3 of 3): it guards the rule and doesn't show the change.

### Phase 4: Housekeeping this audit met

- [x] **4.1 `kit-pr-audit/SKILL.md` back under 250 lines** (255 on `main` since
  kit#80's audit; 256 with the row kit#85's audit added). Move section 3's claims
  table into a file next to it. Repo-local: no bump, no eval run.
  **Result (2026-12-20):** the table is `kit-pr-audit/claims.md`, pointed to from
  section 3 in the form `kit-skill-review` gives; `SKILL.md`'s length is in the
  Progress log row.
- [x] **4.2 An audit's screenshots don't go into the body either.** `audit-pr`
  section 6 sends a confirmation in the browser to `kit-browser:browser-check`, whose
  last step puts screenshot links in the PR body with `gh pr edit`. `audit-pr`
  already sets aside `review-tests`' and `watch-pr-ci`'s body edits; this one isn't
  named. Add it with row 1 (same file). Found by the consistency check on kit#85's
  fixes; no audit has done it yet.
  **Result (2026-12-20):** section 6 names it: the links go in the report.

## 5. Decisions

- **R1 (2026-12-18, user):** rows 1 to 3 of section 6 go before the active plan's
  row 14 (V1), after its row 13d, as its row 13e; rows 4 to 7 after V1 (row 4 moved
  before V1 later: R6). The steps
  stay in this file, and that plan's Order points here (its D18). Why before: V1 is
  meant to need no immediate change, and `unreviewed-commit` is in 14 of 19 audits.
  It costs three more PRs, with a `kit-dev` and a `kit-ci` suite run, ahead of V1.
- **R2 (2026-12-18, user):** step 1.1's rounds stop after three when fixes keep
  changing code; the commits no round read are then listed in the body, for the
  audit. Why three: a second round found real defects often and a third still found
  some (kit#78's third found nine); no audit read ran a fourth.
- **R3 (2026-12-18, user):** no `audited` label. Step 2.2's ledger finds reports by
  their heading and lists merged PRs with none.
- **R4 (2026-12-18, user):** lens 8 asks for targeted mutations outside the author's
  list, with `review-tests` in full mode kept for a diff that changes many tests
  (step 3.2). As built: the lens picks its mutations before the author's list may be
  read, and `audit-pr` section 4 adds the ones outside it (the step's Result).
- **R5 (2026-12-18, user):** an audit's report is always a new PR comment (kit#85).
  It's what makes step 2.2's search one rule for every repo.
- **R6 (2026-12-20, user):** row 4 goes before V1 too, as part of the active plan's
  row 13e: it is cleanup (it carries what row 3 left in `audit-pr`), its one
  dependency, row 2, is built, and V1 should need no immediate change. Rows 5 to 7
  stay after V1, and each ends in a decision, not an open row:
  - **Row 5 (the ledger)** is built once ten audits have posted a report in step
    2.1's table form (the V1 rollout's PRs will supply most): before that it has
    nothing to parse but made-up data. **Review by 2027-02-15** if the count hasn't
    been reached: build it on what there is, or set a new date.
  - **Rows 6 and 7** are decided at the first harvest after row 5 merges, from
    `scripts/audit-ledger.sh --summary`. Row 6 is built (its baseline first) if
    `tool-fact` or `hostile-input` is in a third or more of the tabled audits, row 7
    (the `delegate` brief first, the new agent only if a trial of the brief fails)
    if `stale-elsewhere` is; otherwise the step is closed as not needed, with the
    counts in its Result. Why wait: rows 1 to 3 change how every PR is reviewed, and
    section 6's last paragraph already asks whether a kind thins out before a second
    rule is added. **Review by 2027-03-31** whether or not the ledger exists.

## 6. Order

**Work down this table, top to bottom.**

| # | Steps | State | Why it's here |
|---|---|---|---|
| 1 | 1.1 with 2.1, 3.2, and 4.2 (one `kit-dev` PR: `work-step` step 6, `audit-pr` sections 3, 5, 6, 7, 8, and one row of its section 4) | done | The largest kind first; the four share two files and one suite run. Before V1 (R1) |
| 2 | 1.2 with 4.1 (kit scripts and repo-local skills, no bump; opened stacked on row 1's PR) | done | Needs 1.1's meaning of "covered". Before V1 (R1) |
| 3 | 3.4 (`kit-ci`, and `audit-claims.sh`; with a `kit-browser` patch and a harvest lesson, as the step's Result says; opened stacked on row 2's PR) | done | Independent; small. Before V1 (R1). Part of its skill half came ahead, in a harvest PR (the step says which) |
| 4 | 1.3 (a `kit-dev` minor, with what row 3 left in `audit-pr`, and a `kit-ci` patch from row 3's audit; opened stacked on row 3's PR) | done | Needs 1.2's review lines. Before V1 (R6) |
| 5 | 2.2 | next, after V1: once ten audits use 2.1's table, or at its review date (R6) | Parses 2.1's table |
| 6 | 3.1 | after row 5: built or closed on the ledger's counts, or decided by 2027-03-31 (R6) | Baseline and spend: the user's yes first |
| 7 | 3.3 | after row 5: built or closed on the ledger's counts, or decided by 2027-03-31 (R6) | A gate proposal: the user's yes first |

After row 5, run `scripts/audit-ledger.sh --summary` at each harvest, and compare the
kinds with section 2's table: a kind a row above was meant to move earlier should
thin out in audits of PRs opened after that row merged. If it doesn't, the rule isn't
being followed or isn't loading: that's a finding for the row's skill, not a reason
for a second rule.

## 7. Progress log

| Date | Step | PR | Notes |
|---|---|---|---|
| 2026-12-18 | The plan written, from the audit of kit#85 | kit#85 | Section 2's reading of 19 audit reports; nothing built. The audit's own fixes are in the same PR: `audit-pr-posts-the-report`'s fixture now names the PR body, so the case fails on the skill as it was before kit#85 (3 of 3 runs proposed `gh pr edit`). |
| 2026-12-18 | R1 to R4 answered by the user | kit#85 | Rows 1 to 3 before V1, as the active plan's row 13e, built from this file; three review rounds at most; no label; lens 8 becomes targeted mutations. |
| 2026-12-20 | Row 1: steps 1.1, 2.1, 3.2, 4.2 | kit#89 | Every round's fix commits get a round, three at most (`work-step` step 6 owns it); `audit-pr/report-form.md` with the findings table and the kinds; lens 8 is targeted mutations; an audit's screenshots stay out of the body. `kit-dev` 1.17.0. Also the two follow-ups from kit#88's audit (`work-step`'s opening, the eval ceiling at 12 dollars), and the active plan's rows for its row 13d |
| 2026-12-20 | Row 2: steps 1.2, 4.1 | kit#90 | `scripts/review-stamp.sh` records each round (`--record`), lists each commit with its round (`--list`), and names the unread ones for the pre-push hook's new warning (`--unread`); `test-plan-draft.sh --reviews`; `audit-claims.sh` marks each commit by the body's rounds and, in the same clone, by that record; `kit-pr-audit`'s claims table is `claims.md` (`SKILL.md` 256 to 247 lines). Opened stacked on kit#89, which merged first. No plugin changed: no bump, no eval run |
| 2026-12-20 | Row 3: step 3.4 | kit#91 | `watch-pr-ci`: the PR's CI line names a job that didn't run; `audit-claims.sh`: a check that isn't required and didn't pass is a ✘; `ci-github-actions`: ruleset check names and app ids read from a commit (kit-ci 0.5.5); `browser-check`: an audit's screenshots go in its report (kit-browser 0.1.18); `kit-pr-prep`: checklist lines ride in the fix commits. Opened stacked on kit#90 |
| 2026-12-20 | Row 4: step 1.3, and R6 | kit#92 | `kit-pr-prep` runs `audit-claims.sh` on the author's own PR once CI has finished; `pr-body.md`: a count or an "all" names its command, the mutation line its count; `audit-pr`'s "CI is green" row names the other jobs (kit-dev 1.18.0). From kit#91's audit: `watch-pr-ci` sends CI's results for a PR that isn't yours to a comment, and `dependency-upgrades`' triage comment records them (kit-ci 0.5.6). R6: row 4 before V1, rows 5 to 7 after it with a condition and a review date each. Opened stacked on kit#91, which merged first |
