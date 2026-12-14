# Commits that need care (work-step step 7)

Read this before committing a change split into several commits, or a formatting-only
change. The rest of step 7 (messages, pushing, the PR) still applies.

## One change, several commits

- **After `git rm`, every deletion is already staged.** Check `git status --short`
  before each commit, or `git reset` first and stage each commit's paths from scratch
  (`git add -A <paths>`). If one `git add` fails (a pathspec for a file `git rm`
  already removed) and the commit runs anyway, it sweeps in every staged deletion: in
  one repo a docs commit briefly held a whole code removal.
- **Each commit has to pass on its own**, so here a test goes in the commit with the
  code it drives, not in one before it. A file shared by the parts, such as a
  barrel (`index.ts` re-exporting each new module), has to be split with them, or an
  earlier commit's tests import names only a later commit exports. Once they're all
  committed, with nothing uncommitted, and before the first push (redoing a pushed
  commit takes a force-push), run the fast tests at each one:
  `git rebase --rebase-merges --exec '<unit test command>' "$(git merge-base <start> HEAD)"`
  (`<start>` is what step 3 branched from: `<remote>/<base>`, or a stacked branch's parent)
  stops at the first commit that fails, and `git rebase --abort` puts the branch back
  as it was. It starts where the branch forked, so nothing moves onto a newer base;
  without `--rebase-merges` it flattens a merge commit and rewrites the branch even
  when every commit passes (git 2.56). Note `git rev-parse HEAD` before it and check
  it's the same after. Don't
  check with `git stash --keep-index` before each commit: `git stash pop` conflicts on a file
  whose staged and unstaged edits touch or sit next to each other (git 2.56; edits far
  apart pop clean). In one repo a commit was redone after its
  tests failed alone.

## Formatting-only changes

A new formatter rule or a reformat after an upgrade gets its own commit with no
behavior change. List it in `.git-blame-ignore-revs` so `git blame` skips it. Use the
hash **as it lands on the base branch**, after merge, because squash and rebase
merges rewrite hashes. If the repo squash-merges (the profile's **Branching → Merge
method**), put the reformat in its own PR. Otherwise the squashed commit mixes
formatting with behavior, and ignoring it would hide real changes from blame.

Never let a reformat touch files that must stay as shipped (already-run migrations,
vendored or generated code). Add those to the formatter's exclude list instead. A
reformat isn't behavior-free just because a formatter made it: plugins such as
`prettier-plugin-organize-imports` remove unused imports and reorder the rest.
Compare each file's imported names before and after, and run the tests.
