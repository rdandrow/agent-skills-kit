# Changelog: kit-browser

What changed in each version for a repo that uses this plugin, newest first, and what
that repo has to do, if anything. A version is released when it reaches `main` (the date is its tag's, in UTC); its
tag is `kit-browser--v<version>`. Versions before 0.1.7 are in the tags and the git history.

## 1.0.0 (2026-12-22)

The first stable version. Nothing changed since 0.1.19 and nothing breaks: the number
now promises what the kit's README says under **Compatibility**.

Nothing to do.

## 0.1.19 (2026-12-22)

- `browser-check`'s `publish-shots.sh`: the check for a name already in the PR's gist no
  longer goes through a pipe that could, with a very long file list, miss a match.

Nothing to do.

## 0.1.18 (2026-12-21)

- `browser-check`: for a PR that isn't yours to describe (one you audit, a dependency bot's), the screenshot links go in the report or triage comment you post, never into that PR's body.

Nothing to do.

## 0.1.17 (2026-12-20)

- `browser-check` has a new file next to it, `before-after.md`, which section 3 says to
  read before a before/after comparison: both sides served as production builds,
  content that differs per request routed to one fixed response, noise taken out of
  the shots and proved (a mask whose locator matches nothing raises no error), canvas
  charts that redraw on resize, and an exact diff from a clean folder. A dev server
  the session didn't start is left running.
- Section 2 also measures what a screenshot can't show: an app-shell page that
  scrolls as a whole, and a list whose height jumps when a row changes state. A faked
  native bridge doesn't replace an end-to-end test of each call through the real one.
  Nothing to do.

## 0.1.16 (2026-12-17)

- `browser-check` says where each file next to it is by its path from the skill's base
  directory (`without-browser-tools.md`, the scratch-check template, `publish-shots.sh`).
  It says to open `without-browser-tools.md`, and `kit-testing:playwright-e2e`'s
  `cases-and-traps.md`, with Read rather than search for it. Nothing to do.

## 0.1.15 (2026-12-13)

- `browser-check` checks controls in combined states after a style change, measures
  panels at the narrow viewport, and checks a path only a native shell starts by
  faking its bridge object.

Nothing to do.

## 0.1.14 (2026-12-13)

- `browser-check`'s description is now strict YAML (it had an unquoted `: `, which a
  strict parser such as Ruby's refuses), with the same triggers.
- It says what "the scratchpad" means when a session has none (a `mktemp -d`), and
  that `without-browser-tools.md` and `scratch-check.template.ts` are in the skill's
  own directory, not the repo.

Nothing to do.

## 0.1.13 (2026-12-09)

- `browser-check`: what to do when the repo has no Playwright CLI, when browser tools
  come and go, or when there are none: moved, unchanged, to `without-browser-tools.md`
  next to the skill, which "Pick the tool" now points to. This makes room in the skill
  for later lessons. Nothing to do.

## 0.1.12 (2026-12-08)

- `browser-check`: cleanup closes the browser a browser MCP server opened for the
  session (a headed one otherwise stays open until the session ends). It leaves the
  user's own browser and the server process alone. Nothing to do.

## 0.1.11 (2026-12-07)

- `browser-check` says to note a stale-build guard on the profile's **Browser → Stale-build guard** line, which exists for it, not under **Tool quirks**. If this repo's profile has the note under **Tool quirks**, move it. Otherwise nothing to do.

## 0.1.10 (2026-12-07)

- Added this changelog. Nothing to do.

## 0.1.9 (2026-12-07)

- An eval case only. Nothing to do.

## 0.1.8 (2026-12-07)

- A shorter description for `browser-check`, with the same trigger phrases. Nothing to do.

## 0.1.7 (2026-12-07)

- `browser-check` builds its "before" screenshots at the commit the branch forked from, not the base branch's tip, so UI merged since the fork no longer shows up as this branch's change. Nothing to do.
