# Restructuring code without changing what it does

For an item that splits an oversized file, or moves logic out of a page or component
into tested modules, where nothing a user sees should change. It replaces
`work-step` step 4's test-first for the split; the rest of the skill still applies.
From one repo's splits of several 1,700-line UI files: mutation checks found four
untested behaviors and one vacuous test, and eight page variants came out
pixel-identical to the base branch.

## 1. Pin today's behavior first

1. List what the file does that a user would notice: clicks, keys, uploads, what
   shows when. Tests written after the code usually check rendering, so most of the
   list is untested.
2. Write behavior tests against the **current** file, through the DOM or the public
   interface. Build expected dates, numbers, and times with the code's own
   formatting options and an explicit time zone, not literals
   (to see how, load `kit-testing:review-tests` (if it's enabled) only to open `quick-checklist.md` at that skill's base directory with Read, not by searching).
3. Run them **and the type checker** (step 4's rule): they must pass on the old code.
   A failure is a wrong test or a bug. A bug gets its own commit later, test-first;
   don't fold it into the split.

## 2. Move logic out, test-first

- Pure logic (parsing, validation, maps of keys to actions) goes to a module with its
  own tests. Write the test first: it fails on the missing module, the right reason.
- Move the code **unchanged**. Something that looks wrong while you move it is noted,
  kept, and fixed in a separate commit.
- Set-up that runs on import (registering a library's parts, a global plugin) moves
  with the component that needs it, not the page, or the new component works only
  when the page was imported first. Test it directly: import the module alone, then
  check the set-up happened (page tests usually mock that component, so deleting
  the import survives them all). Resetting modules between cases may not undo it:
  load `kit-testing:review-tests` (if it's enabled) only to open `mutation.md` at that skill's base directory with Read, not by searching.

## 3. Split the template or the file

- Keep the parent's import path, so callers and mocks don't change, and keep every
  id, label, and text the tests and users rely on.
- Two copies that turn out to differ (a link built two ways, a class one lacks)
  become one part with a parameter per difference, a test per parameter, and a
  follow-up item to pick one. Don't unify them in the split.
- Styles scoped to the old file stop applying to markup moved into a child: check
  each rule, and let the pixel diff (section 4) settle it.
- No "while I'm here" change to layout or behavior: put it on the plan.

## 4. Prove nothing changed

1. All tests pass, the old ones included. An old test may need a change to its
   set-up only, never to its assertions: list each in the PR.
2. Mutation-check the new tests (step 5): delete each wiring line (an emit, a
   listener, a guard) and each condition, one at a time. A survivor is untested
   behavior: add a test. If a survivor shows a "bug" had no visible effect, correct
   what you wrote about it. Put the mutations in the PR, so "all killed" can be
   checked.
3. Compare before and after screenshots of every page that uses the file, in every
   viewport and theme the profile names, with an **exact** pixel diff: a 1%
   tolerance can hide a changed label on a full page. Compare a production build
   with a production build (a dev server's CSS can round sizes differently), and
   serve any random or remote content (images, times) as one fixed response in both
   runs. `kit-browser:browser-check` (if it's enabled) has the before/after mode.
4. Put line counts in the PR: before, after, and each new file.
