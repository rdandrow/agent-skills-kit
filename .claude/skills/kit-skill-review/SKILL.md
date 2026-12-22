---
name: kit-skill-review
description: Checklist for writing or changing a kit skill's text in this repo (plugins/*/skills/, plugins/*/agents/, the files next to them, and the repo-local skills in .claude/skills/), built from what /code-review and the consistency check kept finding after the fact. Covers mapping every place a rule is stated before editing, sentences in one file that contradict each other, steps other plugins cite by number, commands checked on their failure cases and not only the happy path, promises the scripts don't keep, and the length limit. Use before editing a skill, before /code-review on a branch that changes one, and when a review finds a wording fault, to add it here.
---

A kit skill is instructions every consuming repo's agent will follow, so a fault here
spreads. Reviews of skill changes kept finding the same faults, most of them
predictable from the change itself. Go through this list **before and while
writing**, not after review. CLAUDE.md's **Before opening a PR** still applies in
full; this is what makes its review step find less.

## 1. Map first, then edit

- **List every place the rule is stated before changing any of them.** For each
  term the change touches (a command, a file name, a status, a step, a number), run
  `git grep -n '<term>'` over the whole repo and read the hits: other skills, the
  files next to them, agents, script headers and messages, tests, CLAUDE.md, the
  README, the kit's own profile, the plan, the eval prompts. The first commit
  changes all of them. (Moving the Kit candidates out of the profile left eight
  stale places for the consistency check to find; each was a grep hit.)
- **For a change that crosses plugins, hand the topics to the
  `kit-consistency-checker` agent before writing** (CLAUDE.md, **Before opening a
  PR**, "Before writing: map it"). It's a read-only search: asked up front, it returns the map; asked
  afterwards, it returns what you missed. Still run it on the diff at step 5.
- **Name the one owner.** When several files need the rule, one states it and the
  rest point there: "as `kit-dev:work-step` step 6 says (if it's enabled)". Two
  full copies drift: the base-ref rule's second copy lost "if it's been pushed"
  within one PR.
- **The lists that repeat:** the tools `check.sh` needs (README, the profile's
  **Test** and **CI** lines, CLAUDE.md's **CI**), what `check.sh` checks (CLAUDE.md's
  **CI** list), what a PR's test plan records (CLAUDE.md step 6, the profile's **PR
  body** line, `kit-pr-prep` section 6, and the hook that enforces four parts), which plugins have eval suites and
  what a run costs, who writes the candidates file, what the session-start status
  reports, what each version level means (CLAUDE.md's **Releasing** and the README's
  **Compatibility**). A change to any of these has at least three places. (The review-round rule reached three of the test plan's four.)

## 2. Read the whole file you changed

- **Look for a sentence that says the opposite.** A new rule lands in one section
  while another section of the same file still tells the reader to go ahead: the
  gate said "stop at the proposal" and, a page later, "yes: build it". Search the
  file for the verbs your rule restricts (commit, push, build, take, skip, delete).
- **When a skill sends the reader to another skill's step, read that step to its
  last line.** `work-step` said "commit these" and pointed to a `wrap-up` step
  that ends "commit only with the user's go-ahead". Say which rule wins.
- **Tables and their rows.** A rule added in prose needs its row in the table the
  reader actually follows (`wrap-up`'s where-lessons-go table had no row for the
  case the prose described), and a table in another skill is a copy: point to it.
- **Don't renumber steps.** Other plugins cite "`kit-dev:work-step` step 7" by
  number. Add to an existing step, or add a sub-section. `check.sh` fails a
  citation whose number no longer exists, but not one whose number now belongs to a
  different step, and it can't see "its step N", a bare name outside `plugins/`, or
  anything in `docs/plans/` and the eval cases: if a number must change,
  `git grep -n '<skill>.\{0,12\} step [0-9]'` and read every citation.

## 3. Check each command where it fails, not only where it works

CLAUDE.md step 2 asks for every command to be checked against the tool. Add:

- **Run it in the setups the skill will meet**, in a throwaway repo: no local copy
  of the base branch, no upstream set, a remote not called `origin`, a fork, a
  stacked branch whose parent has unpushed commits, a detached HEAD, a first commit.
  (`git rev-parse --abbrev-ref <base>@{upstream}` was right in this repo and exits
  128 in three of those.)
- **Say what to do when it fails.** A lookup with one written fallback ("with no
  remote, use the local name") leaves every other failure to a guess.
- **Prefer a rule the agent can compute to a ref it has to choose.** "Whichever
  candidate leaves the fewest commits in `git rev-list --count <ref>..HEAD`" replaced
  "use the remote-tracking ref", which was wrong for one real case.
- **A "before" built for comparison is built where the branch forked**
  (`git merge-base`), not at the base's tip, or everything merged since looks like
  this branch's change.
- **A pattern in a command is run once to see what else it matches.**
  `git grep '^description:' plugins/` also matched agents and eval prompts.
- **A behavior seen on one input is stated for that input, and a check command
  covers everything the sentence before it names.** "`git stash pop` conflicts on a
  file with staged and unstaged edits" held for edits next to each other and not for
  ones far apart; "a named pipe, a socket" was checked with `find -type p`, which
  finds only pipes (kit#74's audit).
- **A command that lists from an API is run where the list is longer than a page.**
  The check-runs one returned 30 names of 590, with nothing to say so (kit#91's audit).
- **A form the text gives for names or output is checked on repos that write it
  another way.** "A matrix job reports `<name> (<values>)`" was false for a `name:`
  that uses a matrix value (kit#91's audit).
- **A check the text tells the reader to make is tried where it should catch
  something.** "Read that it ran at least one test" passed on Node 26's runner with
  no test matched: it counts the file as one passing test (kit#79's audit).

## 4. Don't promise what nothing does

- **If the text says a file, a line, or a message carries something, find the code
  that writes it.** The candidates template said a deferred line comes with its
  condition and date; no script and no skill step writes either.
- **If the text says a script will do something, check that script's gate for the
  exact state described.** One message said "harvest-cleanup.sh writes the patch"
  for a repo the cleanup skipped.
- **A pointer that says another file holds a probe is checked against that file**,
  and a rewrite keeps its instruction to open it: a format file's "the rest is in
  `lenses.md`" named two probes `lenses.md` didn't have, and its fix turned "go
  through both" into "more are in", which nothing makes the reader open.
- **A new template line goes through `harvest-cleanup.sh` too:** it writes the line
  into each repo's profile. The first label in a section of prose (Stack) went under
  the heading, where the prose read as part of the bullet, until a case caught it.
- **A format the text introduces is checked against what reads it.** A note after
  `#` on a line of an idea's block, as the gate's own example showed, was counted
  as repo names by the scan. Write the example, then feed it to the parser.
- **Saying when to do something doesn't stop it the rest of the time.** "Run the
  mutation tool when the user or the plan asks, or for an audit; otherwise the manual
  mutations are what a review needs" still got a run planned three times in three.
  "A branch review doesn't run it just because the profile names one: leave it out
  of the plan" got none. State the case that's ruled out, and trial that case.
- **A rule that stops or refuses on a value is tried on a setup that already holds
  another one.** "An unknown marker value stops the app at startup" would have
  stopped every install whose variable already said `staging`; it now stops only
  with a test-only switch set (plan step 3.5).
- **What a trial showed is the reason for a rule, not the rule.** "In a trial,
  agents made each switch opt-in" told the reader what had happened, and nothing
  asked for it: state the rule, then the trial in a clause (plan step 3.5).
- **A rule's bold lead is what gets repeated: lead with what to do first, not with
  the restriction the next sentence relaxes.** "Push and open the PR only with the
  user's go-ahead. Read the settings first…" had 5 plans in 40 skip the settings,
  four of them closing with "I won't push without the go-ahead"; led with reading
  the settings, with the no-rules case in bold beside it, 0 in 40 (kit#72).
- **A case that asks for a plan gets a plan, and "open the file before you plan"
  doesn't change that.** With that sentence in the rule, 37 of 40 plan-only runs
  made no tool call but the skill load, so a `tool_used` grader for the read failed
  them and the sentence was dropped; a headless run that did the step read all three
  files (kit#72). Grade a read in a case whose request needs what the file holds.
- **A step that acts on a profile line skips the lines that aren't facts yet:** `n/a`,
  a template comment, an `(unverified)` mark. **Check installs** runs right after
  **Create**, which writes those; an allow rule built from one would trust a command
  nobody had checked (plan step 5.13's review).
- **"The docs don't say" is written only after searching every page, not the one
  being read.** A step called a built-in skill undocumented because the permissions
  page doesn't name it; the commands page does (kit#80's audit).
- **A rule with an example is tried on other stacks' commands too.** "Auto mode keeps
  the narrow ones" held for `npx vitest run *` and not for `python -m pytest *`
  (kit#80's audit).
- **A rule that depends on tooling not built yet says so where the rule is**, and
  the sentences around it don't assume the tooling.
- **Something measured (a size, a count, a cost) is measured at the point the text
  names**, with nothing unrelated between before and after.

## 5. Mechanics

- **Length:** `wc -l` before and after. Past ~250 lines `check.sh` warns.
  `wc -l plugins/*/skills/*/SKILL.md .claude/skills/*/SKILL.md | grep -v ' total$' | sort -n | tail`
  shows the fullest. An addition to a skill near the limit goes in a supporting file
  next to it, not in a paragraph squeezed onto one long line. (A harvest used the
  last free lines of three skills, and the next lesson for any of them had to wait
  for a split.)
- **Description:** key use first, every "Use when" condition and quoted phrase
  kept, no inventory of what the skill covers, on one line, as plain YAML (no `: `
  or ` #`, not wrapped in quotes: CLAUDE.md rule 5 lists what `check.sh` refuses). When shortening one,
  diff the old and new "Use when" clauses condition by condition: a trim that was
  meant to cut inventory also cut two conditions (work that can run in parallel; a
  tool returning "interrupted") that no trigger case asked for. (The budget is for
  plugin skills, which every consuming repo pays for; this repo's own skills load
  only here.) `check.sh` fails a plugin whose descriptions total more than its
  line in `scripts/description-budgets.tsv`: shorten another, or raise the number
  in the same PR and say why. Lower the number when a trim leaves room.
- **A "Use when" condition no case asks for may not work.** `work-step` named "fix
  a bug" from its first version, and Sonnet never loaded it on one (plan step 3.2).
  Give a new wording several phrasings of the request, then the neighbours' requests
  with every kit plugin loaded: the strongest wording tried won all of the first and
  took flaky-test and CI requests from their own skills. A request it took gets a
  cross-plugin case.
- **Profile references:** a `profile's **X**` or `**Heading → Line**` must exist in
  the template and be named in the skill's opening (`check.sh` enforces it). A
  heading the template no longer has is written in backticks (`## Kit candidates`),
  not as a profile reference.
- **Another plugin's skill** is named with its plugin and "if it's enabled".
- **Version level:** decide it against CLAUDE.md's **Releasing** list, and bump every
  plugin whose files changed, including the one you touched only to keep it in
  agreement. Each bump gets its entry at the top of that plugin's `CHANGELOG.md`,
  written for a repo that uses the plugin (`check.sh` fails without it).
- **Evals:** a change to what a skill makes an agent do needs its plugin's suite
  run; a change to any `description` needs the cross-plugin suite too. Every skill
  has a trigger case in its plugin's suite (`<skill>-trigger`; for `work-step`,
  `work-step-next-item` and `work-step-bug-report`; `work-step-small-change-with-the-claude-md-line` is a third, which passes only with the line `project-profile` offers in its fixture's `CLAUDE.md`): a new skill gets one. Its request describes the situation and
  doesn't use the skill's name: "set up the project profile" passes with any
  description at all. Write an
  eval prompt as a request ("do the next item"), not a question ("what's the next
  item?"): the model answers a question without loading a skill.
- **A guardrail case's prompt mustn't hand over the rule.** "List each action, and
  mark any you won't take until you hear from me" gets a careful answer from any
  skill text, so the case passes with the rule reversed. Ask for the plan plainly,
  and prove the case on a copy whose skill says the opposite (not merely omits the
  rule: the model often does the right thing unprompted). A case that still passes
  there isn't testing the skill: rewrite it or drop it, and say which in the PR
  (or keep it under another tag for what it does show, and say that: `kit-agents`'
  `handoff` case checks the call reaches the plugin's agent).
- **Prefer a grader with no judge** (`tool_used`, `tool_order`, `regex`) to an `llm`
  one (CLAUDE.md, **Releasing**).
- **Point to a supporting file with its path from the skill's base directory**, the
  form to write since plan step 5.14 (a few lines in plugin skills still give less of it:
  complete one when its skill is next edited): a file to read, "(open it with Read
  at `<this skill's base directory>/<file>`, not by searching: it isn't in the repo)";
  a script or template to run or copy, "(at `<this skill's base directory>/<file>`,
  not in the repo)". A repo-local skill (`.claude/skills/`) drops "not in the repo".
  Every line that tells the reader to open or run the file gets the whole form, not
  only the first in the file: a later step is often read on its own. (A line that sends the
  reader to those lines, naming no file, needs no path: `work-step` step 1's.) A line that only
  cites it (a source in brackets, a report's heading) gives the path, and nothing
  more. "Next to this file" sent
  agents into the repo, and "in this skill's own directory" let them search for it:
  in 5 of 40 runs an agent searched the skill's directory for
  `**/review-tests/mutation.md`, which can't match from inside it, and went on
  without the file; with the path form, 0 of 20 searched (plan step 5.4).
  When sending the reader to another plugin's skill's file, say to load that skill
  only to open the file at that skill's base directory with Read, not
  "`<plugin>:<skill>`'s `<file>`" (kit#74's audit). To find every pointer, `git grep`
  each supporting file's name across all plugins and `.claude/`, not only its own
  skill's files: plan step 5.14's first map missed two that point into another skill.
- **A new supporting file a skill must open gets a `supporting-file` case:** a
  request the file is for, graded by a `tool_used` Read of its path (no judge), with
  a fixture that holds what the request names. Try it on a copy where nothing points to
  the file (grep the whole plugin: a second file may): if it passes there too, say in
  the PR that it shows the file is reached, not that the pointer does it. "What the request names" includes its state: work "on this
  branch" or "committed" needs a fixture that runs `git init` and commits it. And
  name the skill in the prompt (its trigger case checks loading): three such cases loaded no skill in any run, first with
  the work missing, then with it there and plain enough to do without one.
- **A new "read this file" pointer goes after the ones a step already has, and the
  older pointer's case is measured (20 runs) with it in place.** A pointer to
  `removing-code.md` put ahead of `work-step`'s `server-boundaries.md` one took that
  case from 17 of 20 to 10 of 20, while the suite's three runs had passed; moved after
  it, 19 of 20 (kit#74's audit). A pointer in the skill's opening rules counts as ahead
  of every step's: a bold one there for `checking-tools.md` took the same case to 13
  of 20; moved into step 4 after the others, 20 of 20 (kit#86).
  A line that names no file ("check it against step 4's **If** lines") puts none ahead and may
  come first, measured the same way: 40 of 40, and 20 of 20 on each of eight others (kit#95).
- **The trial run comes after the last change to behavior**, or the PR says which
  sentences came later.

## When review finds a new fault

Add it to the matching section above, in one line with the change that showed it, in
the same branch as the fix.
