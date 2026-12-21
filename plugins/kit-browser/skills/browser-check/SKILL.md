---
name: browser-check
description: Look at the running app in a real browser to verify a user-visible change (screenshots at desktop and phone width in light and dark mode, console and network errors, logged-in pages, scripted interactions, before/after diffs against the base branch, screenshots as PR evidence). Use for any user-visible change, for dependency or build-tooling PRs that could affect the UI, when browser MCP tools hang or return "interrupted", and whenever "check it in the browser" or "does it look right" comes up.
---

Read the **Browser** and **Run** sections of `.claude/project-profile.md`. They cover the
harness (a repo-specific Playwright check suite, browser MCP tools, or neither), which
pages and accounts to check, viewports and themes, and known tool quirks. If the profile is missing or those sections aren't filled in, use `kit-dev:project-profile` (if it's enabled) or ask the user. Don't guess.
Start the app first (`kit-dev:run-locally`, if it's enabled; otherwise the profile's
**Run** commands).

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

**No Playwright CLI in the repo, browser tools that come and go, or none at all?**
Read `without-browser-tools.md` (open it with Read at `<this skill's base directory>/without-browser-tools.md`, not by searching: it isn't in the repo) before choosing: it has the path
for each, including the MCP run-code tool that section 1 falls back to with no CLI.
With no browser tools at all, say plainly that you did no visual check yourself.

## 1. Browser MCP tools (quick looks)

Reuse an already-open page for the app's host instead of opening new ones. Prefer an
accessibility snapshot (`readPage`-style tools) for structure, headings, and focus, and
a screenshot for layout and theme.

**"Interrupted" doesn't mean failed.** Some environments return "interrupted before a
result was received" even when the action went through. Don't retry in a loop, since
repeated calls can make the hang worse. Instead:

1. Check the page list or banner that comes with the next result. If the title or URL
   changed to the target, the call worked, so carry on from there.
2. If a screenshot call hung, don't retry it. Switch to a scratch check (section 2),
   or the run-code tool when the repo has no Playwright CLI (`<this skill's base directory>/without-browser-tools.md`).
3. Retry an MCP call at most once, and only after confirming the first attempt had no
   effect.

As soon as a check needs more than one action in sequence, or any MCP call hangs
once, switch to section 2 (or the run-code tool, when there's no CLI). Record the
quirk in the profile's **Tool quirks**.

**A locator timeout: snapshot before retrying.** One server's page silently went back
to `about:blank` mid-session; a 30-second `setInputFiles` timeout was the only sign.
If the snapshot shows `about:blank`, navigate again and redo the setup.

**Screenshot file names:** in `@playwright/mcp`, a screenshot given a `filename` is
written relative to the workspace root, not `--output-dir` (its `--help` says so). In
one repo, four screenshots landed in the repo root. Leave the name out, or give a path
inside the output directory.

**Canvas UIs** (Konva, Fabric, plain `<canvas>`): the shapes aren't in the
accessibility tree, and a screenshot alone can't show sizes or positions exactly.
Check by numbers as well: read the scene graph with the evaluate tool (Konva exposes
`window.Konva`, whose `stages[0]` holds the nodes and their `getClientRect()`), map
canvas to screen coordinates from the stage's bounding rect and scale, and compare an
HTML overlay with the node it covers by their rects. Record the recipe in the
profile's **Browser** section.

## 2. Playwright CLI scratch checks

Browsers aren't installed by `npm ci`, and each Playwright version pins its own
Chromium build. On a fresh clone, or after a `@playwright/test` bump, run
`npx playwright install chromium`. "Executable doesn't exist at …/ms-playwright/…"
means that step was skipped.

1. If the profile names a harness, use it: its variables, its paths, and its login
   helpers. Otherwise, **before copying the template, check the repo's e2e fixtures
   and lint rules.** Some repos forbid importing `@playwright/test` directly, or raw
   locators, in spec files. A copied template then fails lint and CI. If the repo has
   e2e page objects and fixtures, build the scratch check on them
   (`kit-testing:playwright-e2e`, if it's enabled). If not, copy `scratch-check.template.ts` (at
   `<this skill's base directory>/scratch-check.template.ts`, not in the repo) into the configured `testDir` as `_scratch-<name>.spec.ts`, so the config
   discovers it. Either way, keep the `_scratch-` prefix, ideally gitignored, and run
   the repo's lint on it once.
2. Run only that file, in one project. `npx playwright test <path> --list` shows the
   config's projects in brackets (`[desktop] › …`): pass the desktop Chromium one as
   `--project=<name>`, or the check runs once per project, needing browsers that may
   not be installed and writing over its own screenshots. A name the config doesn't
   define fails with "Project(s) … not found", and a config without projects needs
   no flag. Point output at the scratchpad for throwaway runs (this session's
   scratchpad directory, or a `mktemp -d` if there isn't one, its printed path written
   into each command; "the scratchpad"
   means the same below).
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

**After a style change, check each control in combined states** (selected and
hovered, open and hovered), by computed style as well as a screenshot: in one repo,
narrowing a hover rule raised its specificity above the pressed state's, and the
selected tool's icon vanished on hover. No screenshot had the pointer on it.

**Measure what a screenshot can't show.** At the narrow viewport, each panel that must
show its content (`scrollHeight <= clientHeight`). In an app-shell layout (panels
that scroll inside a full-height page), at every width, with the panels filled past
the window, that the page doesn't scroll (`document.scrollingElement`'s
`scrollHeight <= clientHeight`). And a list's height before and after a row changes
state: a row whose controls change by state moves everything below it, which shots
of one state at a time don't show (one owner found a 12-pixel jump by clicking);
reserve the tallest state's height. Load `kit-testing:playwright-e2e` (if it's
enabled) only to open `cases-and-traps.md` at that skill's base directory with Read,
not by searching: **Layout and images** has the first two cases.

**A path only a native shell starts** (a menu command, a file dialog) can be checked
on the page's side in a plain browser: give the page a fake of the bridge object
before it loads (`page.addInitScript` setting a `Proxy`: the real members for what's
under test, no-ops for the rest, and the command listener kept on `window`), then
call the listener. Each call between page and shell still needs a test end to end,
through the real bridge (`cases-and-traps.md`'s **An Electron app**, opened the same way).

**Logged-in pages:** use the profile's **URLs / accounts** approach, usually a
seeded or throwaway local-only test account created by a helper script. Never use a
person's real account, and never put passwords or TOTP secrets in the profile or in
scratch files. Auth rate limiters and sessions live in the dev database or cache and
survive between runs: checks that share a user run serially (`--workers=1`), and the
account helper should clear the limiter keys its flow uses. In one repo, two false
failures (a parallel password-reset race, then the login limiter) came before the
helper cleared them.

**If screenshots hang against a dev server, take them against a production build.**
In one repo `page.screenshot` timed out against a framework's dev server at a
different step each try; against a build it ran cleanly the first time. Don't debug
the dev-mode hang: serve a build with the profile's **Run** commands (ask if it
doesn't say how), and rebuild after each change (see the stale-build section below).

## 3. Before/after against the base branch

Use this for dependency PRs, CSS and layout changes, and refactors that shouldn't
change the look. **First read `before-after.md`:** open it with Read at
`<this skill's base directory>/before-after.md`, not by searching (it isn't in the
repo). It's how to make the two runs differ only in the branch.

1. **Baseline:** check out the commit this branch forked from
   (`git merge-base <base> HEAD`, after a fetch, with `<base>` the base branch's
   remote-tracking ref when there is one: a local base that's behind, or a base that
   has moved on, shows other merged work as this branch's) in a throwaway worktree in the scratchpad.
   Apply the profile's **Run → Worktree setup** in its order (files to copy, then a
   real install of dependencies, then generated code and marker files). **Don't symlink dependency directories** whose
   tools resolve paths from their real location (Composer's `vendor/` is the known
   case), or the "before" server ends up running the branch's code. Build it, then
   serve it on a different port from the branch's build (background task), and wait
   on a ready check. Both sides are builds, never one a dev server (`before-after.md`
   section 1).
2. Capture the baseline with `toHaveScreenshot` and `--update-snapshots=all`, pointing
   at the baseline port and an output dir in the scratchpad. Do this from a
   `_scratch-` spec, never from a harness spec whose baselines are committed:
   `--update-snapshots` would overwrite them. The output dir only holds results: the
   baseline images themselves are written **beside the spec**, in
   `<spec file>-snapshots/`, inside the repo (unless the config sets
   `expect.toHaveScreenshot.pathTemplate`, `snapshotPathTemplate`, or `snapshotDir`;
   then find them with `git status --short`). Step 3 needs them there. Take noise
   out of the shots and prove you did, rather than raise the threshold
   (`before-after.md` sections 3 and 5).
3. Build the branch and serve it on its own port (background task, ready check), then
   run the same check against it, without the update flag. Failures write `-expected.png`,
   `-actual.png`, and `-diff.png`. Read the diff: is each difference intended, a regression, or noise?
4. **Clean up:** stop the build servers you started, then
   `git worktree remove --force <dir>`, and delete the baseline images step 2 wrote.
   Only delete what this run created: `git ls-files <snapshots dir>` must print
   nothing first. An ignore rule for `_scratch-*.spec.ts` doesn't cover
   `_scratch-x.spec.ts-snapshots/`, so check `git status --short` shows none left.

**Make sure you're checking your working tree, not a stale build.** Some stacks
silently fall back to the last production build when the dev server dies, or when its
marker file (for example a "hot" file) goes missing. Other tools, such as a test runner
sharing that file, can delete it while the dev server keeps running.

- The best defense is a harness guard. Have the check config refuse to run against the
  dev URL unless the dev server's marker exists and the server it names answers, with
  an explicit opt-in variable for intentional build checks. Note the guard in the
  profile's **Browser → Stale-build guard**.
- If a dev-server check fails in a way your edit should have fixed, confirm the page
  HTML has the dev client (for Vite, `@vite/client`): without it the dev server isn't serving,
  so restart it if you started it (ask if you didn't) or restore its marker. A build check rebuilds after each edit.

## 4. Screenshots as PR evidence

Only do this after the user approves pushing. GitHub has no API for PR attachments
(drag-and-drop uploads only work in the web editor), so host the images somewhere and
link them. Use the profile's **PR screenshots** method if it has one. Otherwise use
`publish-shots.sh`, which sits in this skill's base directory, not the repo:

```sh
<this skill's base directory>/publish-shots.sh <pr-number> <image>...
```

- Each PR gets its own **secret gist**, titled "Screenshots for <owner>/<repo>#<n>".
  Running the script again for the same PR adds to that PR's gist.
- It prints Markdown image links pinned to the gist revision it just pushed, so later
  edits to the gist can't change what reviewers saw.
- It converts PNGs to JPEG when `sips` (macOS) is available.
- Image names can only use letters, digits, `.`, `_` and `-`. Names already in the
  gist are refused (case-insensitive), and so is `README.md`.
- If a run fails after creating a gist, it deletes that gist.
- Git authenticates through `gh auth git-credential` for those commands only, so the
  user's git config isn't changed.
- It assumes one person publishes per PR at a time. Concurrent runs, or a second
  account, can create a second gist.
- To remove a PR's images later, find the gist with `gh gist list`, then run
  `gh gist delete <id> --yes`. The images then stop showing in the PR.

**Never commit screenshots to the repo, on any branch.** An orphan screenshots branch
has been tried: every clone downloads it, and its history only grows.

Put the links in the PR body under `## Screenshots` (for a PR that isn't yours to describe, such as one you audit or a bot's, in the report or triage comment you post, never that PR's body). For before/after, use a
two-column table: `| Before (<base>) | After (this branch) |`. Give the baseline copies
a `-before` suffix so names don't collide. Start from the body the PR has now
(`gh pr view <n> --json body -q .body > <file>`), add the section to that file (or
replace the one an earlier run added), check its size, then run `gh pr edit <n> --body-file <file>`. A body written from scratch
erases what other steps recorded there.

**Secret gists are unlisted, not private.** Anyone with the link can open them, and a
public PR shows them. Only publish seeded or fake data. Never publish 2FA setup pages,
QR codes, secret keys, recovery codes, `.env` values, or real user data. Prefer
first-screen shots, plus a full-page shot only when the whole layout is the point.

## Cleanup

- Delete scratch checks, the `-snapshots/` directories they created (section 3 step 4),
  and large scratch output.
- Stop any extra servers you started and remove worktrees.
- **Close the browser a browser MCP server opened for this session**, once its last
  check is done, with the server's close tool (`browser_close` in `@playwright/mcp`;
  read its description first: 0.0.86 closes the browser and every tab, another build
  only the page). An isolated one loses its logins; a later call opens a new one. Left
  alone, a headed one stays open until the session ends: in one repo, about 22 hours.
  Never the user's own browser, or one open before the check, and not the server
  process: the client stops that at exit.
- Then follow `kit-dev:run-locally` step 5 (if it's enabled): stop what you started,
  and nothing else.
