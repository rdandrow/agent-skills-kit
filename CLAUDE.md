# agent-skills-kit

A Claude Code plugin marketplace of reusable skills. Each skill holds a **workflow**
(or guidance for a kind of work: see **What belongs in the kit**).
Each consuming repo supplies its **facts** (commands, ports, base branch, plan source,
tooling quirks) in its own `.claude/project-profile.md`.

## Layout

- `.claude-plugin/marketplace.json`: the catalog. Every plugin under `plugins/` is
  listed here.
- `plugins/<plugin>/.claude-plugin/plugin.json`: name, version, description.
- `plugins/<plugin>/CHANGELOG.md`: what changed in each version for a repo that uses
  the plugin, newest first. Its newest entry is always for the version in
  `plugin.json` (`check.sh` fails otherwise).
- `plugins/<plugin>/skills/<skill>/SKILL.md`, plus any supporting files next to it.
- `plugins/<plugin>/agents/<agent>.md`: sub-agent definitions (`kit-agents`). They're
  **read-only** (an explicit `tools` list with no Write, Edit, or Bash: Bash can't be
  limited per command in an agent file), read the profile, and return a fixed report
  format. The skill that delegates to them verifies every finding and makes every
  change. `scripts/check.sh` enforces the read-only rule and rejects the frontmatter
  fields plugin agents ignore (`hooks`, `mcpServers`, `permissionMode`, `initialPrompt`).
- `plugins/kit-dev/skills/project-profile/template.md`: the profile skeleton.
  **Its headings are the contract** that every skill reads by name.
- `plugins/kit-dev/skills/project-profile/kit-candidates-template.md`: the skeleton
  of a repo's `.claude/kit-candidates.md`. **Its comment is the one copy of the
  candidate line format**: `scripts/kit-candidates.sh` parses that format, and
  `harvest-cleanup.sh`, `sync-installs.sh`, and the shipped `check-profile.sh`
  compare a repo's comment with it, so
  change the comment and the parser together.
- `plugins/<plugin>/evals/<case>/`: regression evals for that plugin's skills
  (`prompt.md`, `graders/*.md`, and a `fixture.sh` named by `case.yaml`). Every
  plugin has a suite, with at least a trigger case for each skill (a plain request
  that must load it). A guardrail case (tagged `guardrail`) grades what a skill makes
  the agent propose against one of its rules; there's one only where the case fails
  on a copy whose skill says the opposite, which most rules don't allow: the model
  keeps them unprompted. A few cases are neither: `kit-agents`' `delegate-names-the-agent`
  (tagged `handoff`) grants the agent tool and checks the call reaches the
  plugin's read-only agent by name, and the cases tagged `supporting-file` check
  that a skill opens the file next to it that the request calls for. `scripts/run-evals.sh <plugin>` runs one (see **Releasing**).
- `evals/<case>/`: the cross-plugin suite, for cases that load more than one plugin:
  which of two neighbouring skills a request loads. A case names its plugins in
  `prompt.md`'s frontmatter (`plugins:`, paths relative to the case) and carries the
  tag `cross-plugin` there, on one line (`tags: [cross-plugin, …]`). It lives at the repo root because a case can load only plugins
  under the directory the run is given. `scripts/run-evals.sh cross-plugin` runs it.
  It ships to no one, so changing it needs no version bump.
- `scripts/description-budgets.tsv`: the most each plugin's skill and agent
  descriptions may total, in bytes. `check.sh` fails a plugin that's over (rule 5, below).
- `scripts/check.sh`: the baseline. The pre-commit hook runs `scripts/check.sh --fast`
  (everything but the script tests, in seconds) before every commit; run it in full
  before a push, which the pre-push hook does again on the pushed commit.
- `scripts/kit-worktree.sh <dir> <branch>`: a worktree for a kit branch in one
  command (fetch, `git worktree add --no-track`, `npm ci`), in a directory you name
  under the scratchpad (a branch only origin has is checked out at origin's commit
  instead, tracking it). Do branch work there: another session may be using the
  main checkout. `--detach <commit>` gives one with no branch, for an eval run.
- `scripts/review-stamp.sh`: the author's record of what each `/code-review` round
  read (`--record <level> <range>`, after each round), kept in the clone's git
  directory; `--list` prints each commit with its round, or "no round" (**Before
  opening a PR**, step 4).
- `scripts/lib/`: helpers two or more scripts source, one copy of each (`repo.sh`
  for the scripts that read source repos; `eval-stamp.sh` for `run-evals.sh`,
  `audit-claims.sh`, and the pre-push hook). Their cases are in the test files of the scripts that use them.
- `scripts/tests/`: the scripts' own tests, run by `check.sh`. One `<script>.test.sh`
  per script, each a list of cases (`lib.sh` explains the format) against throwaway
  repos and made-up term lists. `prove.sh` shows the cases can fail.
- `.claude/agents/`, `.claude/skills/`: this repo's own review aids (`kit-skill-review`,
  `kit-script-review`, `kit-plan-review`, the consistency checker, `kit-pr-prep`, the order to run **Before opening a PR** in, and `kit-pr-audit`, what a
  kit PR's audit adds to `kit-dev:audit-pr`: its test plan checked again on a clean copy, with `scripts/audit-claims.sh <pr>` for the checks that need no judgment) and the `harvest` skill with its
  `promotion-gate.md`, not published. `check.sh` holds these agents to the same read-only rule.
- `docs/plans/`: multi-PR plans for the kit itself. The profile's **Plan → Source of
  work** says which one is active, if any. Load the repo's `kit-plan-review` skill before
  writing a plan or changing its steps: it lists what reviews of the plans kept
  finding. Like everything here, plans are public: no consuming-repo
  names. A plan's Progress log names the PR that completed each step: write `kit#?`
  in a new row until the PR is open, then its number in a follow-up commit on the
  branch. `check.sh` warns about the placeholder locally and fails on it on GitHub
  Actions; any other text in that column fails everywhere.

## What belongs in the kit

A kit skill is one of two things:

- **A workflow** an agent runs: steps, checks, and a stopping point (start the app, do
  a planned item, review tests, triage a dependency PR).
- **Guidance** for a kind of engineering work: rules, traps, and design checks. This
  reaches beyond the dev loop, to how the code itself is built (how an API layer
  reports errors, how a service checks its own health).

Either one belongs here when both hold:

1. **It holds across stacks once the profile supplies the facts.** That includes a
   tool repos on different stacks share: a test runner, a CI service, a browser
   driver, a dependency bot, git, a package manager. It excludes what one
   application framework or library does (how one web framework routes, when one
   auth library runs its hooks): that stays in the repo, as a local skill or a
   profile quirk.
2. **It came from real work:** an incident, a local skill in use, or a request the
   user made while doing real work. Not speculation.

Out of scope: one repo's facts (its profile), one repo's rules (its `CLAUDE.md` or
conventions skill), how to use one application framework, and product decisions.
The same test, and the same gate, apply to a new sub-agent.

**A section before a skill.** Something in scope goes into an existing skill when
one fits, as a section or, where the skill is near its length limit (rule 6 below),
a supporting file next to it. It becomes a new skill only when none fits. Every skill's
description is in every session of every repo that enables its plugin, and Claude
Code drops descriptions once the listing passes its budget (1% of the context window,
unless `skillListingBudgetFraction` in the settings says otherwise): the built-in
skills are mostly served first (observed), then the rest, least-used dropped first. In
the three repos checked, everything fit on a 1M-token window, at 0.8% to 0.9%, and no kit
skill kept its description on a 200k one (plan step 5.10; the README says what a repo can set). A new section costs nothing there. A new skill's description
is paid for by shortening others in its plugin (the gate's G4), unless the user
agrees to raise the plugin's budget.

**One repo's evidence is enough for a new skill**, if it passes the promotion gate
(`.claude/skills/harvest/promotion-gate.md`; the plan behind it is
`docs/plans/skill-promotion.md`). A harvest takes a skill-shaped candidate as far
as a proposal to the user, records it in `.harvest-ideas` with what it waits on and
a review date, and doesn't hold it back only because a second repo hasn't asked;
the skill is written once the user says yes. A candidate line's `deferred`
status means the same thing in a consuming repo: waiting on a condition the harvest
named.

## Rules for kit skills

1. **No project facts.** No repo names, absolute paths, ports, specific npm scripts, or
   one project's quirks. If a skill needs a fact, read it from a profile heading. If the
   heading doesn't exist, add it to `template.md` first. `scripts/check.sh` enforces
   part of this. Add new consuming repos' names to the gitignored `.forbidden-terms`
   file (one term per line, `#` for comments), which `scripts/scan-terms.sh` reads for
   `check.sh`, the pre-push hook, and PR-text scans.
2. **Read the profile first.** Every skill except `project-profile` opens by naming the
   profile sections it needs, and falls back to the `project-profile` skill or asking
   the user. Never guess. `scripts/check.sh` enforces the mechanical part: every
   `**Heading → Line**` or `profile's **X**` reference must exist in `template.md`, its section must be named
   in the skill's opening (the text before its first `##`), and that opening must
   name the `project-profile` skill as the fallback.
3. **Cross-references use the namespaced name** for skills in other plugins
   (`kit-testing:review-tests`) and say "if it's enabled". Within a plugin, the bare
   name is fine. `scripts/check.sh` flags a backticked bare name from another plugin,
   and a namespaced name that doesn't exist.
4. **Keep the guardrails** that came from real incidents: no hard waits, never weaken a
   gate, never `git checkout -- <file>` to undo a mutation, only stop what you started,
   push only with approval, never use `max`/`ultra` review unless asked.
5. **Descriptions decide when a skill triggers, and every one is paid for in every
   session.** Write them as "what it does + Use when …": the key use first, then the
   concrete trigger phrases. Leave out the inventory of what the skill covers; the
   body holds that. Each plugin's descriptions have a total they may not pass
   (`scripts/description-budgets.tsv`, checked by `check.sh`): to grow one, shorten
   another or raise the number in the same PR and say why. Keep each on one line
   (`check.sh` refuses a block scalar: it would be counted as nothing), as plain YAML,
   not wrapped in quotes: `check.sh` refuses `: ` in it (a strict parser, such as
   Ruby's, refuses the whole frontmatter), ` #` (it starts a comment; a tab counts as
   the space in both), a trailing colon, and a first character YAML reads as syntax
   (a quote, a bracket, a comma, `- `, and the like), and a value of one word (YAML can
   read it as a number, a boolean, a date, or null). Reword it instead. One space
   follows the key's colon, and a `when_to_use` isn't left empty. A change to a description
   needs its trigger case run (**Releasing**). The hard limit is 1024 characters.
6. Keep each SKILL.md under ~250 lines. Move long reference material into supporting
   files next to it. `scripts/check.sh` warns past 250.

## Before opening a PR

Every skill here becomes instructions for every repo that enables the kit, so a bug
here spreads. Each PR needs all of the following; the numbers are the order the
test plan records them in. The repo's `kit-pr-prep` skill says when to start each
one (some while writing, some side by side), so that nothing reads a tree that's
being edited and nothing is run twice.

**Before writing: map it.** The steps below find faults after the fact, and for
three PRs running most of what they found was predictable: a rule changed in one
file while five others stated it. So, before the first edit:

- Load the checklist for what you're changing: the repo's `kit-skill-review` skill
  for skill or agent text, `kit-script-review` for a script, `kit-plan-review` for a
  plan.
- For each rule, command, file name, or status the change touches, `git grep -n` it
  across the whole repo and list every place that states it. The first commit
  changes all of them.
- For a change that crosses plugins, give those topics to the
  `kit-consistency-checker` agent *now*, with no diff: it returns the map. Step 5
  still runs it on the diff afterwards, where it should find little.

**Once per clone:** run `scripts/install-hooks.sh` (and once more in a clone set up
before the pre-commit hook existed: it has only the pre-push one). Its pre-commit hook
runs `scripts/check.sh --fast` on the working tree before each commit and refuses the
commit when that fails: the lint, the budgets, the step citations, the version bumps,
ShellCheck, and the rest, without the script tests. It is an early look, not the gate,
and it means a branch's first commit under `plugins/` carries its version bump and
changelog entry. Never bypass it with `git commit --no-verify` either. Its pre-push hook scans every
commit not on that remote's tracking refs (messages, authors and committers, file
names, and added lines) for `.forbidden-terms`, then runs `scripts/check.sh` on the
pushed commit, and refuses the push on any failure. Never bypass it with `git push --no-verify`: fix the commit
instead. What it does when the remote's tracking refs can't tell it what's new, and
two things that aren't refusals:

- **A push to a URL no remote is configured with, or a first push to a named remote
  just added,** is scanned from the root commit: nothing is known to be there, and
  another remote may hold what it must not get. That refuses the push over a term an
  old commit added and a later one removed. The hook says so; if the history is already
  there, add the URL as a remote if it isn't one, and `git fetch <remote>` first.
- **A commit only another remote has is scanned as new.** In a fork setup, commits
  pulled from the upstream are scanned on their way to the fork. To count a remote's
  commits as published, name it: `git config --add kit.publishedRemotes <remote>`
  (each push then says it skipped them).
- **It warns when the pushed branch has changed an eval suite's content and no
  passing run is on record** (**Releasing**), naming the suites with each one's
  command and `scripts/run-evals.sh --unstamped` for all of them, to run from a
  checkout of the pushed branch with nothing uncommitted (each reads the checkout it
  runs in), on every push until the run is made.
  The push goes ahead.
- **It warns the same way about each commit the branch has added under `scripts/`,
  `plugins/`, or `.claude/` that no recorded review round read**
  (`scripts/review-stamp.sh`), from where the branch left the default branch, so a
  stacked branch's list takes in its parent's. A merge is named when its result
  isn't git's own (a conflict resolved by hand; the script's header has two more cases). Such a commit gets a round, or goes
  on the PR's list of commits no round read. When it can't check, it says so. The push goes ahead.

1. **`scripts/check.sh` passes locally.** CI can't run the project-name check (it needs
   the local `.forbidden-terms`), so local runs and the pre-push hook are the only
   places that check runs. A missing `.forbidden-terms` fails the check, so without it
   every commit (the pre-commit hook) and every push is refused.
2. **Check it against the tool.** Before any review, check every command, flag, and
   tool behavior the branch recommends or runs against the tool itself: its `--help`
   (from the version the text is about), its official docs, or its source. A review
   reads the diff, not the tool, so it catches these late or not at all: one stop
   command went through three review rounds and still shipped deleting the user's
   login registration, which the tool's help and source would have shown. If something can't be
   checked (the tool isn't installed, the docs don't say), say "unverified" next to
   it **in the skill text**, so the agent that follows the skill knows to check first.
3. **Trial a behavior change.** When the branch changes how a skill acts (a command
   it runs, what it stops or deletes, the order of its steps), not just its wording,
   run the changed skill once, headless, from the working tree, and read what it
   actually did:

   ```sh
   claude -p "<a request that should trigger the changed behavior>" \
     --plugin-dir <kit>/plugins/<plugin> --output-format stream-json --verbose \
     --permission-mode dontAsk --allowedTools "<only what the trial needs>" \
     --max-budget-usd 2 --no-session-persistence </dev/null > "$SCRATCH/run.jsonl"
   <kit>/.claude/skills/harvest/summarize-run.sh "$SCRATCH/run.jsonl"
   ```

   Run both from the trial directory, not from the kit: the skill acts on the
   directory `claude -p` starts in. `$SCRATCH`, here and below, is the session's
   scratchpad directory, or a `mktemp -d` if there isn't one, its path written into
   each command (a variable doesn't outlive one); never empty.

   - **Where:** a throwaway repo in the scratchpad with a small profile, when that
     can show the behavior. Otherwise a throwaway worktree of a consuming repo, cut
     from its base branch. Never a consuming repo's own checkout.
   - `--plugin-dir` replaces an installed copy of the same plugin for that run. The
     summary's `plugins:` line proves it: the copy under trial shows as `@inline`.
   - `dontAsk` refuses a tool call nothing allows and the run carries on, so the
     summary shows what the skill *tried* (`DENIED`) without it happening. Two things
     allow a call besides `--allowedTools`. Commands the CLI treats as read-only
     (`echo`, and the like) run regardless: observed, a `touch` was refused and an
     `echo` ran. And `permissions.allow` rules in the settings in effect still apply
     (the user's; a project's only once its directory is trusted, which a fresh
     worktree isn't). If the user's settings allow commands the trial must not run,
     add `--setting-sources ""`: no user, project, or local settings load, which
     also drops the repo's other enabled plugins, so pass each one the skill needs
     with another `--plugin-dir`. A `permissions.ask` rule in those settings wins over
     `--allowedTools`: observed, a `git push` was refused with all of Bash allowed.
     Allow only commands that are safe in that directory: the run is real.
   - A headless run can't edit files under `.claude/`, such as the profile: on CLI
     2.1.332 every such Edit was refused, under `dontAsk` and `acceptEdits`, even with
     an explicit `Edit(.claude/**)` rule, while an edit elsewhere in the same
     directory went through. For a skill that edits the profile, the refused call is
     the evidence: read the text it tried to write, with
     `jq -r 'select(.type=="assistant") | .message.content[]? | select(.type=="tool_use") | .input | .new_string // .content // (.edits // empty | map(.new_string) | join("\n"))' run.jsonl`
     (an Edit's `new_string`, a Write's `content`, a MultiEdit's edits).
   - **Check the summary for the skill's `Skill` call before reading anything else
     in it.** A request that doesn't name the skill may never load it, and the run
     then shows what the model does unaided (one audit's first trial). And an allow
     rule matches the start of the command: `Bash(gh run list:*)` refused one that
     began `SHA=…;` (observed, the same audit). Ask for plain calls with literal values.
   - The PR's test plan gets the summary's lines that matter, under **Trial run**.
     Run `scripts/scan-terms.sh` on the summary first: a run recorded in a consuming
     repo holds its file names.

   A wording-only branch says "Trial run: n/a (wording only)".
4. **`/code-review` on `origin/main...HEAD`**, after a `git fetch` (a stale local
   `main` once made a review read another PR's code; `kit-dev:work-step` step 6
   says the same for any repo: the base's remote-tracking ref, not the local name): `high` if the branch touches `scripts/`,
   workflows, or shell commands inside skills; `medium` for skill wording only. Never
   `max` or `ultra` unless the user asks. Verify each finding yourself before fixing
   it, then fix confirmed findings in follow-up commits on the branch, and review
   those commits too: a round for each round's fixes, until one's fixes change no
   code and no rule, or three rounds have run (`kit-dev:work-step` step 6 owns the
   rule; the test plan lists each commit no round read). Record each round when it
   returns, before any fix (the range is read when it's recorded), `scripts/review-stamp.sh --record <level> <range>`: the record is the
   author's word, kept in the clone's git directory, and `--list` prints each commit
   with the round that read it. With no target the
   review diffs the session's checkout (`origin/HEAD...HEAD`, plus what's
   uncommitted); a target (a range, a branch, a PR number, or a file path) replaces
   that (the skill's Phase 0), and the files it opens around the diff still come from
   the session's checkout. So review a branch in another worktree from a session
   started in that worktree. From any other checkout, give `origin/main...<branch>`
   after the level and nothing else (one review started elsewhere read a branch that had already merged), with
   that checkout clean, and expect what it opens for context to be that checkout's.
   Never add the worktree's path: the review takes a path as its target.
5. **Search the other skills for the same topic.** Each review reads one diff, so it
   misses a contradiction with a skill the branch didn't touch (one skill once said to
   symlink a dependency directory into a worktree while another forbade it). For each
   tool, command, or rule the branch changes, search the whole repo (`git grep -n '<topic>'`,
   which covers `.claude/`, `CLAUDE.md`, and the README too) and make the other files
   agree, or cross-reference the one that owns it. To get a second pair of eyes on it,
   save the diff (`git diff origin/main...HEAD > "$SCRATCH/branch.diff"`, or `...<branch>` from another checkout, as step 4 says) and hand it to the
   repo's read-only `kit-consistency-checker` agent (`.claude/agents/`): it lists each
   topic the diff changes and quotes every other place that contradicts it, is stale,
   or should cross-reference it. Open each line it cites before changing anything; its
   report is a lead, like any sub-agent's.
6. **The PR's test plan** records the check run, a **Checked against the tool**
   list (each command, flag, or behavior, and the help text, doc page, or source that
   confirmed it; "none" for a branch that recommends no commands), the **Trial run**
   summary or why none was needed, each review round with its level and the commit
   it ended at, each finding with how it was resolved (or why it was rejected), each
   commit no round read, and the
   other-skills search. `scripts/test-plan-draft.sh` drafts the parts that come from
   a run's saved output (the check, prove.sh's table, the eval runs, and the review
   rounds from `scripts/review-stamp.sh --list`) from those logs;
   the rest is written by hand.
7. **Scan the PR title and body before posting them.** They never pass through
   `git push`. In Claude Code sessions in this repo, a `PreToolUse` hook
   (`.claude/hooks/scan-pr-text.sh`, set in `.claude/settings.json`) blocks
   `gh pr|issue|release` commands that post text to this repo when the command or its
   `--body-file` names a consuming repo, and fails closed when it can't tell. Still
   scan first, so a block isn't the first you hear of it: write the body to a file and
   run `scripts/scan-terms.sh <body-file>` (pipe the title to `scripts/scan-terms.sh -`).
   Don't hand-type `grep -f .forbidden-terms`: it misses terms on lines with inline
   comments. It's a safety net for **accidental** leaks, not a security boundary: it
   reads shell text, so an obfuscated command could get past it, and this scan step
   stays the primary control. The same hook refuses a `gh pr create` for this repo,
   or a `gh pr edit` that replaces the body, whose body lacks one of four parts of
   the test plan (step 6): the "Checked against the tool" list, the "Trial run" line,
   the `/code-review` level, and the other-skills search. It looks for those
   phrases, with the level (`low` to `ultra`) on the line that names `/code-review`
   or the next one; a part that doesn't apply still gets its line saying so. For a PR
   whose body was never a test plan (Dependabot's, one opened by hand), put CI
   results in a comment, not the body: an edit of that body is refused too. Read-only `gh` commands (`pr view`, `run list`, an `api`
   GET, ...) pass.
   Any other `gh` call gets its whole command and body files scanned, unless the
   command has exactly one `gh` call and it names another repo with a literal,
   unquoted `--repo owner/name` (those repos may name themselves): from this session,
   always pass `--repo` when posting to another repo, in its own command. The hook
   reads the raw command, so text that merely looks like a `gh` call (a quoted example,
   `$(...)`, a relative body file after `cd`) can be blocked too; put such text in a
   file and pass absolute paths.
8. **CI (`Kit checks`) green** on the PR's latest commit before merge, and the body's
   CI line names any other job that didn't run to a pass (`Script tests (macOS)`
   cancelled in the queue isn't "green": `scripts/audit-claims.sh` marks it ✘;
   `Release tags`, skipped on every PR, needs no mention). Once CI has finished, run
   `scripts/audit-claims.sh <pr>` on your own PR and fix what it marks (a ✘ still there, such as a job cancelled in
   the queue and not yet rerun to a pass, is named in the body meanwhile: `kit-pr-prep` section 6): the audit
   starts with the same command. Use the
   `kit-ci:watch-pr-ci` approach: match the run to the pushed SHA, and wait in the
   background.

**New or changed scripts need cases in `scripts/tests/`**, one for each behavior the
change claims, each requiring the script's own message (an exit code alone can pass
for the wrong reason). Load the repo's `kit-script-review` skill before writing the
script: it lists the traps reviews here kept finding (macOS against Linux tools,
failing closed, leaking state, fixtures that trip the checks). Then prove the new
cases can fail with `scripts/tests/prove.sh <spec>`, which applies each break to a
scratch copy with `mutate.sh` and refuses a break whose text isn't there. A break's
test command can take only the cases about the rule it breaks
(`scripts/tests/run.sh <file> --case '<glob>'`; a pattern that matches no case exits
2), which is what keeps a round over `check.test.sh` short. The test
plan records the case count and prove.sh's table; the cases themselves live in the
repo, not in PR text.

## CI

`.github/workflows/ci.yml` runs **`Kit checks`** on every PR and push to `main`, and
after it passes on a push to `main`, **`Release tags`** (below). `Kit checks` runs
`scripts/check.sh`, the same script you run locally:

- the skill and manifest lint, plus the publishable-file scan (minus the
  project-name check, which needs the local `.forbidden-terms`)
- the description budgets: each plugin's skill and agent descriptions against its
  total in `scripts/description-budgets.tsv`
- version bumps (a plugin that changed since the base has a higher version) and
  changelogs (each plugin's newest `CHANGELOG.md` entry is for its version)
- eval fixtures: every heading and label a fixture's profile uses is in `template.md`
- the profile contract (`scripts/skill-contract.awk`): profile references, openings,
  and cross-plugin skill names
- step citations: "`<skill>` step N" (or "section N") must name a `## N.` heading
  that skill has, in the Markdown files under `plugins/` and `.claude/`, this file,
  and the README. Not checked: `docs/plans/`, a `CHANGELOG.md`, the eval cases, "its step N", and
  whether the number still means the same step
- `actionlint` on this repo's own workflows (CI installs it pinned by version and
  checksum; locally, `brew install actionlint` or its releases page)
- ShellCheck on every `*.sh` under `scripts/`, `plugins/`, `evals/`, and `.claude/`, and every
  file in `scripts/hooks/` (git hooks have no extension, so keep only hooks there)
- `claude plugin validate` using the CLI pinned in `package.json`
- the script tests (`scripts/tests/run.sh`): several hundred cases, most of the time
  `check.sh` takes. They need `jq`; without it they're skipped locally with a warning
- each plan's Progress log: a PR number in every row (`kit#?` until the PR is open:
  see **Layout**)

With `CI` set, a missing tool is an error, and so is `scripts/check.sh --fast` (CI
runs the whole check). Locally a missing tool is a warning. On GitHub Actions
a Progress log placeholder is an error too. To use the pinned
CLI locally instead of your global one, run `npm ci`.

The workflow follows `kit-ci:ci-github-actions`: SHA-pinned actions with version
comments, a read-only token, a timeout, Node from `.nvmrc`, and npm caching.
Dependabot bumps the action pins and the CLI pin monthly. It doesn't bump the
`actionlint` pin in the workflow: change its version and checksum together, by hand. `Kit checks` is the
required-check name, so rename it only together with the `main` ruleset.

A second job, **`Script tests (macOS)`**, runs `scripts/tests/run.sh` on
`macos-latest`, where the shipped scripts are mostly used (bash 3.2, BSD tools). It
isn't a required check. It installs ShellCheck and `actionlint` with Homebrew,
unpinned: it tests, it doesn't release.

`Release tags` is the only job with write access (`contents: write`), in three steps:
`scripts/release-tags.sh --list` finds plugin versions not yet tagged on the remote
(git and jq only, so most pushes stop there); `scripts/release-tags.sh` creates them
with `claude plugin tag`, with no token in that step; then a separate step that runs
only `git push` gets the token and pushes them. The CLI never runs where the token is.
Only commits on `main` are tagged. To retry a failed tagging run, run the workflow
manually on `main`.

## Dependabot PRs

Before merging, closing, or deliberately leaving open any Dependabot PR, follow
`kit-ci:dependency-upgrades` and post its triage on the PR. This repo's specifics,
such as how to diff the pinned CLI's output and which evals a CLI bump needs, are in
the profile's **Dependencies** section.

## Using the kit on itself

`.claude/settings.json` declares this repo's own marketplace from GitHub and enables
`kit-dev` and `kit-ci`. A change to the kit goes through `kit-dev:work-step`, as a plan
step does, with its branch in a worktree of its own (`kit-pr-prep` section 1), not a
`git switch` in the main checkout, which another session may be using; a harvest, a
Dependabot PR, and an audit follow their own skills (this is the sentence
`project-profile`'s **Check installs** step 8 looks for). It also holds this repo's two hooks: the PR-text scan
(**Before opening a PR**, step 7) and the session-start harvest status
(**Harvesting from consuming repos**). Its `permissions.ask` rules make Claude Code ask
before the usual commands that push, change a PR, or run a workflow
(`check-installs.sh` has the list; `project-profile` says what gets past them). Its
`skillListingBudgetFraction` keeps skill descriptions on a 200k-token model (the README, **Use it in a repo**). A GitHub source with no ref tracks `main`, so this repo runs the
kit **as merged**, not the working tree and not a release tag, and only once the
plugin's version is bumped: an unbumped change on `main` doesn't reach this repo either. Those skills read
`.claude/project-profile.md`, the kit's own profile.

## Releasing

- Bump `version` in the plugin's `plugin.json` for any change to that plugin, **and
  add the version's entry at the top of the plugin's `CHANGELOG.md`**: a
  `## <version> (<date>)` heading, then what changed for a repo that uses the plugin
  and what it has to do, if anything ("Nothing to do." when that's so). Write it for
  that reader: no plan step numbers, no kit internals. A breaking change says
  **Breaking** and gives the steps. `check.sh` fails a bump with no entry and an
  entry with no bump. Choose
  the level by what a consuming repo relies on (this list is the one place these rules
  live; other skills point here, and the README's **Compatibility** section says the
  same to a consumer: change the two together):
  - **patch:** wording, lessons, and fixes that don't change what a skill or script
    asks for or returns. A lesson that only sharpens a step the skill already has is one.
  - **minor:** a new skill or agent, a new profile template line, a new script, a skill
    or agent that gains a step, or asks for or returns something it didn't (a go-ahead,
    a line in a PR body, a part of its report), or an addition to a shipped
    script's flags, exit codes, or output that callers may read
    (a new flag, a new status, a new exit code). Also a new form for a Kit candidate
    line, or new wording for what a candidate status means, when existing lines and
    the scripts that read them are unaffected.
  - **major:** a renamed or removed plugin, skill, agent, or profile heading or line, a
    removed script or flag, script output a caller reads removed or changed, or a change in
    what a script's existing flag, status, or
    exit code means, or in what an existing Kit candidate line or status means. A
    renamed marketplace is a major for every plugin.
  - **A stack of PRs** bumps once per PR, from the version on its base: the second PR
    of a stack starts from the first one's number. When a design changes in review,
    re-check the level: a change that was minor can become a patch.

  `scripts/check.sh`
  (it needs `jq`) fails when files under `plugins/<plugin>/` changed and the version
  didn't go up to a plain `MAJOR.MINOR.PATCH`. Locally it compares against the merge
  base with `origin/main` (uncommitted and untracked files included), so fetch first;
  on `main` itself that's `HEAD`. During a merge (the pre-commit hook, before the merge
  commit exists) it's the merge base of `origin/main` with `HEAD` and `MERGE_HEAD`
  together, the commit being made, so merging `main` in asks for no bump that `main`
  didn't need. CI passes `KIT_BASE` (the merge commit's first parent
  for a PR, the commit before a push to `main`), so every commit a PR or push adds is
  checked; its checkout fetches full history for this.
- **Before releasing a plugin** (each has an eval suite), run
  `scripts/run-evals.sh <plugin>` and put its output in the PR's test plan (the
  lines `scripts/test-plan-draft.sh --evals <log>` draws from it: step 6). For a
  branch that changes several suites, `scripts/run-evals.sh --unstamped` runs each
  one the pre-push hook would warn about, in turn, and ends with one summary (each
  suite's pass line and cost, and the total); `--dry-run` after it lists them first.
  It reads the checkout it runs in (the branch checked out, uncommitted edits
  included), not a pushed commit, and refuses to bill with no default branch, or no merge base
  with one, to compare with. It compares with the default branch of the remote the branch is pushed to, so for
  a stacked PR it also names what the parent changed: `scripts/audit-claims.sh <pr>`
  compares with the PR's own base. The one
  exception is a version that changes only the plugin's `CHANGELOG.md` and
  `plugin.json`: nothing an agent reads changed, so say that instead. A full passing
  run leaves a stamp (the id of the content it covered, in the clone's git
  directory; `scripts/lib/eval-stamp.sh` says what counts), and the pre-push hook
  warns about a pushed suite that changed and has none. No stamp comes from a run
  narrowed with flags after `--`, one with fewer than three runs per case, one on
  another model or judge than the default, a partial result, a run against a copy, or one
  whose suite was edited while it ran. A bump of the pinned CLI needs every suite
  run too, and neither the hook nor `--unstamped` can see that one (the profile's **Dependencies** section). The warning is a reminder, not proof: the output still goes in the
  test plan. It isn't in
  CI: every run is a real model session billed to whoever runs it (about a quarter
  a case: from about ninety cents for `kit-browser` to about eight dollars for `kit-dev`, and
  about fifteen dollars for every suite; `KIT_EVAL_MAX_USD` caps each run, at 12 by default, with room above `kit-dev`'s; a run it stops is partial and leaves no stamp). A case passes only if all of its runs
  do. A run that failed leaves its trace (what the agent said and did) in the
  results directory, under `failed-traces/`: read it before deciding whose fault
  the failure is. Most often the change altered what the skill makes an agent do: fix
  the skill, or change the case on purpose and say so in the PR, never to get green.
  When the trace shows a right answer that a grader marked wrong, the fault is the
  case's or the judge's: say that in the PR, with the trace's lines that show it.
  - **Prefer a grader with no judge.** A `tool_used` or `tool_order` grader (a
    skill loaded, a file read, an agent called) or a `regex` (a command proposed, or
    never proposed) costs nothing. A `regex` fits only text that's wrong wherever it
    appears: it fails a plan that names a command to rule it out. Use an `llm` grader for
    what those can't tell: what a plan in prose does, and in what order. Those
    are graded by `sonnet` (`KIT_EVAL_JUDGE_MODEL`), not the CLI's default, `haiku`:
    on the same four cases, `haiku` marked 3 right plans in 80 wrong and `sonnet`
    none, for about a quarter more per judged case.
  - The runs get no Bash, Write, or Edit (one `kit-agents` case gets the agent tool,
    and its read-only sub-agent runs for real), so cases grade which skill loads, what it
    reads, and the commands it **proposes**, not what those commands do. A trial run
    (**Before opening a PR**) covers real execution.
  - When a skill gains a rule that came from an incident, add a case for it, and
    prove the case can fail: copy the plugin to the scratchpad, make the rule say the
    opposite there, and run `scripts/run-evals.sh <that copy>`. If it still passes,
    the model is keeping the rule without the skill, and the case shows nothing:
    leave it out and say so in the PR (four of six did, in plan step 2.4). The
    exceptions are cases kept for something else they show, tagged for that and not
    `guardrail` (**Layout**): `delegate-names-the-agent`, and a `supporting-file`
    case, which is tried on a copy where nothing in the plugin points to the file. If it passes
    there too (agents list the skill's directory and open a file by its name), it shows
    the file is reached, not that the pointer does it: keep it, and say so in the PR. For a cross-plugin case, the copy is
    of the whole repo (the files git would publish), since the case loads its plugins
    from there.
  - Ask for the behavior in the prompt the way a user would, and name the skill in
    the prompt only in cases that grade what it makes the agent do: its commands, a
    finding it asks for, or a file it reads (a `guardrail` or `supporting-file`
    case: its trigger case already checks that it loads). A
    prompt that says "show me the commands first" without naming the skill gets an
    answer from memory, with no skill loaded.
  - **Before releasing a change to any skill's `description`,** in any plugin, also
    run `scripts/run-evals.sh cross-plugin` and put its output in the test plan: the
    description decides which skill loads, and that suite is where a neighbour in
    another plugin is checked. A new skill gets a case there when its nearest
    neighbour is in another plugin (the promotion gate's G6), and so does a request
    that a wording you tried took from its own skill. Phrase the request as
    a request: both of the first two cases failed when written as a question ("what's
    the next item, and how will you approach it?"), because the model answered
    without loading a skill.
  - A plugin's suite sits inside the plugin, so changing a case needs a version bump like
    any other plugin file.
- Tagging is automatic: after the PR merges and `Kit checks` passes on `main`, CI's
  `Release tags` job creates and pushes `<plugin>--v<version>` for each new version.
  Check it ran (`gh run list --branch main`). `scripts/release-tags.sh --dry-run` shows
  what it would tag from any branch. The job fails when a plugin changed since its
  version's tag (a reused version number, such as two PRs bumping to the same one).
  Never tag or push release tags by hand: nothing stops a new tag pushed by hand (GitHub's
  docs don't list the workflow token the job pushes with among what a ruleset can
  exempt, so tag creation stays open), and one made before the final
  commit points consumers at unreviewed content. A ruleset that keeps a released tag
  from being moved or deleted is the user's to add (the profile's **CI** section
  says once it's there). Vulnerability reports come in privately (`SECURITY.md`).
- A change without a version bump reaches no one. With the bump, auto-update may
  deliver it, but don't count on it: tell consumers to read
  the plugin's `CHANGELOG.md` and run
  `kit-dev:project-profile`'s `check-installs.sh`, which refreshes the catalog first,
  says whether each repo is behind, and prints the `claude plugin update --scope
  project` commands and each behind plugin's changelog entries (with the file's path), then its
  `check-profile.sh`, which lists the profile lines a release added. It also lists the
  `permissions.ask` rules the repo lacks (`sync-installs.sh` doesn't). See the
  README's "Check that a repo is actually up to date".
- **For the source repos in `.harvest-sources`**, `scripts/sync-installs.sh` does that
  for all of them at once: it refreshes the catalog, runs the update or install for
  each plugin that needs it from each repo's root, puts back a settings file the CLI
  only reordered, and reports each repo's profile lines that differ from the template
  (and a Kit candidates section still to move out of the profile). After the repos it
  prints what arrived: each updated plugin's `CHANGELOG.md` entries above the oldest
  version a repo had, with each repo's old and new version, to pass on to that
  repo's next session.
  Run `--dry-run` first. It changes the repos' plugin installs, so run it only when
  the user says to.

## Harvesting from consuming repos

Run the repo-local `harvest` skill (`.claude/skills/harvest/`) to bring lessons from
consuming repos back into the kit. It relies on gitignored local files:

- `.harvest-sources`: which repos to scan, and when each was last harvested
- `.forbidden-terms`: names that must never be published (read by
  `scripts/scan-terms.sh`; `#` starts a comment)
- `.harvest-ideas`: kit changes waiting on a decision or on more evidence (each with
  what it waits on and a review date; some older ones have only a repo-count bar),
  which the scan checks every time. Deferred ideas live here, not in personal memory.
- `.harvest-state/`: per source repo, the branch tips the last harvest reviewed and
  those of scans not yet marked (the scan writes them), a harvest's decisions (the harvest writes them), and the cleanup
  patch (made from them, or for a move out of the profile alone), and its
  local skills the harvest has decided (`.local-skills`: the harvest writes it, so
  the scan stops flagging them); and `ideas.status`, the ideas that met their bar at the last
  scan (the scan writes it, for the session-start status, which reads review dates
  from `.harvest-ideas` itself).

`scripts/harvest-scan.sh` does the read-only scan, including each repo's new or
changed Kit candidates (parsed by `scripts/kit-candidates.sh`), each repo's local
skills that duplicate a kit skill it loads, that the kit has taken, or that no
harvest has decided, and the ideas that
are due for review or now meet their bar. Candidates live in each repo's
`.claude/kit-candidates.md`. They used to be a section of the profile: the scripts
still read a profile that has one, as one list with the file, and the scan, the
session-start status, and `sync-installs.sh` flag that repo until the section is gone. `scripts/kit-status.sh` prints a short summary
of the same loop from local data (agent-file commits since the last harvest, repos
with candidates still in the profile, ideas
that met their bar or are due for review, installs behind); `.claude/settings.json` runs it when a session starts here (not
after `/clear`), and it prints nothing on a clone without `.harvest-sources` (a linked
worktree reads the main clone's). The session's copy names no source repo. After a harvest merges,
`scripts/harvest-cleanup.sh` turns the
decisions the harvest wrote (`.harvest-state/<repo id>.decisions`) into a patch per
repo for the user to apply; it never changes the repos' files. Once a repo has
merged its patch, a later run finds each decision already applied and says the
decisions file is spent: delete it then (the harvest skill, section 6). The same patch moves
candidates still in a profile into the repo's candidates file, and a repo with no
decisions gets a patch for that move alone. Update a repo's `kit-dev` to 1.0.0 or
later (`scripts/sync-installs.sh`) before its move is applied: an older `wrap-up`
puts the section back. **Never name a consuming repo** in
commits, PRs, or files here.

## Developing against a real repo

From the consuming repo: `/plugin marketplace add ~/code/agent-skills-kit` uses the
local checkout instead of GitHub. Run `/reload-plugins` after editing a skill. That
registers a marketplace with the **same name**, `agent-skills-kit`, so while it's
registered every repo that enables the kit, this one included, runs your working tree.
When you're done, run `/plugin marketplace remove agent-skills-kit`, then
`/plugin marketplace add rdandrow/agent-skills-kit` to go back to `main`.
