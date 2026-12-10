# Running mutations (`review-tests` step 2)

The procedure for the mutations step 2 asks for: `mutate.sh` for one-line changes,
how to read what it reports, and the manual procedure for the rest. `$SCRATCH` is the
scratch directory the skill works in.

## With `mutate.sh`

Use `mutate.sh` (in this skill's own directory, not the repo) for single-line mutations. Write a spec
in `$SCRATCH`, one mutation per line (an optional fifth field picks a repeated match):

```text
<file>	<exact old text>	<new text, or empty to delete>	<single-test command>	[<match number>]
```

```sh
<this skill's directory>/mutate.sh "$SCRATCH/mutations.tsv" "$SCRATCH"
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

**Build output after a mutation session.** Restoring the source doesn't restore what a
test built (one repo's screenshots showed the last mutation's broken logo). The script
reruns each test command on the restored code (exit 3 if it isn't green); after
mutations **by hand**, rerun the build or suite yourself before trusting output.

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
