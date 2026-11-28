---
name: browser-check
description: Look at the running app in a real browser to verify a user-visible change. Covers screenshots at desktop and phone width in light and dark mode, console and network errors, logged-in pages, scripted interactions (menus, dialogs, forms, keyboard focus order), before/after screenshot diffs against the base branch, and screenshots as PR evidence. Also covers what to do when browser MCP tools hang or return "interrupted". Use for any user-visible change, for dependency or build-tooling PRs that could affect the UI, and whenever "check it in the browser" or "does it look right" comes up.
---

Read the **Browser** and **Run** sections of `.claude/project-profile.md`. They cover the
harness (a repo-specific Playwright check suite, browser MCP tools, or neither), which
pages and accounts to check, viewports and themes, and known tool quirks. Start the app
with `kit-dev:run-locally` first.

**Read every screenshot you cite.** A passing run only proves there were no errors. It
doesn't prove the page looks right.

## Pick the tool

| Need | Use |
|---|---|
| One quick look: open, screenshot, or read one page | Browser MCP tools, if available |
| More than one action in sequence (tab order, open a menu then shoot it, fill a form) | Playwright CLI scratch check |
| A variant matrix (pages × viewports × themes) with error checks | The repo's harness if the profile names one, else `scratch-check.template.ts` |
| Before/after diff | Playwright CLI, section 3 |

The Playwright CLI is the reliable path. Browser MCP tools are faster when they work,
but treat them as best-effort.

## 1. Browser MCP tools (quick looks)

Reuse an already-open page for the app's host instead of opening new ones. Prefer an
accessibility snapshot (`readPage`-style tools) for structure, headings, and focus, and
a screenshot for layout and theme.

**"Interrupted" doesn't mean failed.** Some environments return "interrupted before a
result was received" even when the action went through. Don't retry in a loop, since
repeated calls can make the hang worse. Instead:

1. Check the page list or banner that comes with the next result. If the title or URL
   changed to the target, the call worked, so carry on from there.
2. If a screenshot call hung, don't retry it. Switch to a scratch check (section 2).
3. Retry an MCP call at most once, and only after confirming the first attempt had no
   effect.

As soon as a check needs more than one action in sequence, or any MCP call hangs
once, switch to section 2. Record the quirk in the profile's **Tool quirks**.

## 2. Playwright CLI scratch checks

Browsers aren't installed by `npm ci`, and each Playwright version pins its own
Chromium build. On a fresh clone, or after a `@playwright/test` bump, run
`npx playwright install chromium`. "Executable doesn't exist at …/ms-playwright/…"
means that step was skipped.

1. If the profile names a harness, use it: its variables, its paths, and its login
   helpers. Otherwise copy `scratch-check.template.ts` (next to this file) into the
   configured `testDir` as `_scratch-<name>.spec.ts`, so the config discovers it. Keep
   the `_scratch-` prefix, ideally gitignored. If the repo has e2e page objects and
   fixtures, use them (`kit-testing:playwright-e2e`).
2. Run only that file: `npx playwright test <path> --project=chromium`. Point output
   at the scratchpad for throwaway runs.
3. Use role- and label-based locators. Don't guess names: the accessibility tree in
   `error-context.md` next to a failure shows the real ones.
4. **Pass `animations: 'disabled'` to every screenshot** taken after opening something
   that slides or fades in. Otherwise the shot is taken mid-transition, and the test
   passes while the image shows nothing.
5. Wait for state with web-first assertions (`toBeVisible`, `toBeFocused`,
   `toHaveURL`), never `waitForTimeout`.
6. Use full-page shots for overall layout and first-screen shots for detail, because
   very tall pages scale down too far to read.
7. Read at least one light and one dark, one desktop and one phone screenshot.
8. Delete scratch checks when you're done. If one is worth keeping as a regression
   test, give it a real name and location, and say so in the PR.

**Logged-in pages:** use the profile's **URLs / accounts** approach, usually a
seeded or throwaway local-only test account created by a helper script. Never use a
person's real account, and never put passwords or TOTP secrets in the profile or in
scratch files.

## 3. Before/after against the base branch

Use this for dependency PRs, CSS and layout changes, and refactors that shouldn't
change the look.

1. **Baseline:** check out the base branch in a throwaway worktree in the scratchpad.
   Install dependencies there for real. **Don't symlink dependency directories** whose
   tools resolve paths from their real location (Composer's `vendor/` is the known
   case), or the "before" server ends up running the branch's code. Build it, then
   serve it on a different port from the branch (background task), and wait on a
   ready check.
2. Capture the baseline with `toHaveScreenshot` and `--update-snapshots=all`, pointing
   at the baseline port and an output dir in the scratchpad.
3. Run the same check against the branch's port, without the update flag. Failures
   write `-expected.png`, `-actual.png`, and `-diff.png`. Read the diff, then decide
   whether each difference is intended, a regression, or noise.
4. Mask noise (timestamps, relative dates, animated charts) with
   `toHaveScreenshot(name, { mask: [...] })` instead of raising the diff threshold.
5. For a strict comparison, serve both sides as production builds, since a dev server
   injects its own client.
6. **Clean up:** stop the baseline server you started, then
   `git worktree remove --force <dir>`.

If a check fails in a way your edit should have fixed, first make sure the browser is
actually getting your working tree and not a stale build. Some stacks fall back to the
last build when the dev server dies.

## 4. Screenshots as PR evidence

Only after the user approves pushing. Use the profile's method if it has one (for
example a script that publishes to a dedicated branch). Otherwise attach images in the
PR description. For before/after, use a two-column table:
`| Before (<base>) | After (this branch) |`.

**Assume anything published is public.** Only show seeded or fake data. Never publish
2FA setup pages, QR codes, secret keys, recovery codes, `.env` values, or real user
data.

## Cleanup

- Delete scratch checks and large scratch output.
- Stop any extra servers you started and remove worktrees.
- Then follow `kit-dev:run-locally` step 5.
