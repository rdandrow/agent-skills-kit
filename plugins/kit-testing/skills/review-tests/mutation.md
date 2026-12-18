# Running mutations (`review-tests` step 2)

The procedure for the mutations step 2 asks for: `mutate.sh` for one-line changes,
how to read what it reports, the manual procedure for the rest, and how to run and
read a mutation tool. `$SCRATCH` is the
scratch directory the skill works in.

**Not in a working tree something else is reading.** A `/code-review` running in the
background reads the mutated source, and a baseline run tests it. Run mutations in a
separate worktree with its own install (the profile's **Run → Worktree setup**) that
holds the code under review (copy the uncommitted files in), or wait until the other
run ends. A test you fix after a survivor goes back into the main checkout, not the
throwaway worktree, which you then remove (`git worktree remove --force <path>`); if
a baseline ran beside them, run it again after the restores. In one repo, 63 mutations ran beside two reviews, and a baseline was rerun
for the same reason.

## With `mutate.sh`

Use `mutate.sh` (at `<this skill's base directory>/mutate.sh`, not in the repo) for single-line mutations. Write a spec
in `$SCRATCH`, one mutation per line (an optional fifth field picks a repeated match):

```text
<file>	<exact old text>	<new text, or empty to delete>	<single-test command>	[<match number>]
```

```sh
<this skill's base directory>/mutate.sh "$SCRATCH/mutations.tsv" "$SCRATCH"
```

It checks the whole spec first and changes nothing if any old text is missing,
repeated with no match number, or found fewer times than its number (a `sed` that
silently doesn't match makes a mutation look "survived"), or if a test command
already fails on the unmutated code (a typo'd command makes every mutation look
killed). Then, per mutation, it backs the file up, applies it, runs the test,
restores the file, confirms the restore with `cmp`, and adds a row to a Markdown
table for the report (and to a `summary.tsv` whose path it prints, for scripts).
**Read the log of each kill**: a test that fails on an import or compile error proves
nothing about the behavior. A kill marked **`killed?`** has syntax, compile, or
import error text in its log that the passing run didn't print, a hint from a few
languages' errors that doesn't change the exit code. If the test never ran, rewrite
the mutation so the code still builds (mutate a condition rather than delete a line a
following `else` depends on); if the command is itself a type-check or build gate,
the error is the kill.

**Each mutation's test has a time limit**, so a mutant that loops forever can't hang
the run with its file broken: ten times the command's unmutated run, and at least 60
seconds, or `MUTATE_TIMEOUT` seconds if set (`0`: none). The run prints the limit.
A row marked **`timed out`** didn't pass, so it isn't a survivor, but read its log: a
test that catches a mutation only by hanging until the limit is a weak one. On a
timeout, Ctrl-C, a TERM, or a HUP, the script stops the test's process group and restores
the file. Under the limit the test has no controlling terminal, so opening `/dev/tty` fails (with `0` there is no
limit, no such session, and a signal waits for the test to exit). The limit needs `perl` (macOS has no `timeout` command). Without a working
perl the run goes ahead with no limit and says so, and a mutant that hangs then hangs the
run, so install perl if the tests can loop; a `MUTATE_TIMEOUT` above 0 is refused instead.
The note about `timed out` rows is printed on stdout, under the table. The exit code is
still 0 for such a row (it didn't survive), so a script that checks only the exit code
counts it as caught: read the rows.

**A test command narrowed by a test's name** (`-t`, `--test-name-pattern`, `-k`,
`--filter`, `-g`): run it once by hand and find the test's own name among those the
output reports as run: a count can mislead. The script's unmutated run checks only the
exit code, and a pattern that matches nothing can exit 0: Jest 30 and Vitest 5 report
every test skipped, and Node 26's runner reports the file itself as one passing test
(`tests 1`, `pass 1`, `skipped 0`) with none of its tests run (tried). Every mutation
then reads `SURVIVED` and a sound test looks vacuous.
pytest 9 exits 5 there, which the script refuses as a failing command. PHPUnit, Pest,
and Playwright's `-g` are unverified: check before trusting a filtered run. The same goes for a
loop of your own.

**Build output after a mutation session.** Restoring the source doesn't restore what a
test built (one repo's screenshots showed the last mutation's broken logo). The script
reruns each test command on the restored code (exit 3 if it isn't green), which
rebuilds what those commands build. If output you'll trust comes from a build no test
command in the spec runs (a production build a server serves, a generated file), run
that build yourself after the script. After mutations **by hand**, rerun the build or
suite yourself before trusting output.

The script matches one exact, single-line string, so **neither old nor new text can
contain a TAB**: drop leading indentation (with a match number if the rest is no
longer unique), stop before a TAB inside the line, or use the manual procedure below.

## By hand

For a mutation the script can't express (several lines, several files at once):

1. Copy each file to `$SCRATCH` **before its first mutation**. Keep one backup per
   file. If you mutate the same file twice, a second copy would capture the
   already-mutated version.
2. Mutate, then run only the relevant test with the single-test command from the
   profile.
3. Restore from the backup (never `git checkout -- <file>`), then confirm with
   `cmp <backup> <file>` and `git diff <source dirs>`, which should show nothing.

When builds are slow (e2e against a production build), batch related mutations into
one run, restoring each from its own backup.

A loop of your own over several mutations: run its command once and read the whole
output before looping, since a loop that keeps only pass or fail counts shows an
error as an empty result. Under zsh, a command kept in a plain variable
(`V="npx vitest run"; $V file`) isn't split into words, so every run fails with
"command not found": use an array (`V=(npx vitest run)`; `"${V[@]}" file`), or
`mutate.sh`. In one repo, 11 mutations reported nothing until a command was run by
hand.

## What a kill means

**A mutation counts only when the test it was written for fails, for the reason
that test names.** Read which tests failed, not the exit code: in one repo a blunt
mutation for a "does not happen" test failed five other tests, none for that
behavior, and would have been recorded as killed; a sharper one failed that test
alone.

**A test plan that says "all killed" lists them:** file, line, what changed, or which
lines weren't mutated. "Every wiring line and guard" can't be checked, and is easy to
believe: in one repo an audit of a PR that said so mutated 24 lines of its new code
and 10 survived.

## What a survivor means

- **Check that the mutated code runs on the path the test takes** before calling the
  test vacuous. A desktop test of "the menu's Undo reaches a text field" survived a
  mutation of the view's undo handler, because in a text field Undo goes to the
  field's own history and never calls it; mutating where the listener is registered
  failed the test.
- **A survivor that holds only because of today's value** (a version literal equal to
  the package's current version, a default that happens to match): name it in the
  report as equivalent for now, with the condition that ends it. In one repo
  replacing the package version with `"0.1.0"` survived because the version was
  0.1.0.
- **A mutation of import-time set-up** (an import that registers a library's parts
  or a global plugin) survives a suite whose tests mock the module that does the
  import. Its test imports that module alone and checks the set-up happened, and
  resets the library's own state before each case: Vitest's `vi.resetModules()` clears
  only the modules Vitest itself evaluates (read in its source), not a package it
  leaves to Node, so the first case's import satisfies the rest. In one repo deleting
  such an import from two chart components passed all 2000 tests.
- **A check that only the real thing can reach** (a download's signature or checksum,
  a call into a native shell): its mutants survive every test that runs the real
  download. Give the test a stand-in it makes itself (a release it signs with its own
  key, served by a stub in place of the download tool) and try each way of tampering:
  a changed file, a changed list, another key's signature, no signature. In one repo
  removing the checksum comparison passed the full image build; only the stand-in
  caught it.
- **An accessibility check proved by colour:** don't mutate text to the background's
  own colour. axe-core returns a contrast of exactly 1:1 as "incomplete" (needs
  review), not a violation (axe-core 4.14's source), so a scan asserting on violations
  still passes. It cuts the ratio to two decimals first, so a near-identical colour
  counts as 1:1 too (`#fefefe` on white; `#fdfdfd` was a violation). Use a colour
  that's visibly different and still too faint, and read that the mutated scan reports
  a violation.
- **A test that something must *not* happen** (a write that mustn't clear a cache, an
  event that mustn't fire) needs the mutation that makes it happen every time. Check
  that the test's own setup really does the write: an API that silently does nothing
  (an ORM's mass assignment dropping an attribute it doesn't allow, a setter on a
  frozen object) makes the guard pass against the right code and the mutation alike.
  In one repo such a guard survived an "invalidate on every update" mutation until
  the test wrote the attribute the way the app does.

## With a mutation tool

When you run the tool the profile's **Mutation testing** line names (Stryker,
Infection, `pest --mutate`, mutmut, ...), which step 2 asks for when the user or the
plan does, or for an Audit of a test suite (not a PR audit, unless the user asks), and when
you're reading a report from one:

- **Scope it** to the source files or classes the branch changed
  (`git diff --name-only --diff-filter=d <base>...HEAD`, with `<base>` named as step 0
  says), or to one module or namespace for an Audit.
  Then check that the report lists only those: a flag can override the scope (in one
  repo, a "mutate everything" flag ignored the class filter and mutated the whole app).
- **Confirm it runs against this test framework** before trusting its score. Most
  need a coverage driver (PCOV or Xdebug for PHP tools); the profile's line says how
  it's installed.
- **Each survivor is a missing test or an equivalent mutant**, one no input can tell
  from the original (a guard whose fall-through returns the same value). Say which,
  and why. The fix for an equivalent mutant is often to delete the dead code; one
  that's equivalent only for today's value is named as such (**What a survivor
  means**, above).
  Survivors in auth, policy, or middleware code are findings; elsewhere, judge case by
  case.
- **A kill, or a score of 100%, shows that a test can fail, not that it expects the
  right thing.** A test that pins a bug kills the mutants that would fix it. Before
  reporting a file as well covered, find where its behavior is written down (the
  plan, the repo's docs or specs, the issue: step 1), read it, and check each test's
  expected values against it, even when only mutation testing was asked for. Ask the
  user only when nothing written settles it. In one repo a policy scored 100% while
  its test asserted a bug.
- **A timed-out mutant counts as detected** in Stryker's score and Infection's MSI
  (their docs), so a high timeout count can make the score look better than the tests
  are. Pest's `--mutate` documents no timeout state: unverified there.
- **A declaration** (a constant, a property's default value) can show as uncovered
  whatever the tests do, since a coverage driver may never count it as a line that
  ran (seen with PCOV; other drivers unverified). Skip those, and expect a file full
  of them to score low.
- **In CI**, run it on the files the PR adds or changes and write the score to the
  job summary, as a report, not a required check, until the user decides on a
  minimum. In one repo each PR's mutation summary is triaged with this section.
