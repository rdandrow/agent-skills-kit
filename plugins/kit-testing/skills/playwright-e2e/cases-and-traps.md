# Cases a spec misses, and runner traps (`playwright-e2e`)

Each of these passed a suite that was green in one repo. Read the parts that match
the flow you're writing a spec for.

## Layout and images

- **A responsive image is sharp** when the file the browser chose is big enough:
  load `currentSrc` on its own and compare its `naturalWidth` with the displayed
  width times `devicePixelRatio`. Comparing with the `width` attribute, or with the
  `<img>`'s own `naturalWidth` (already adjusted by `sizes`), misses a stale `sizes`.
  Run it in a project with a device scale factor of 2 too (Playwright's
  `Desktop Safari` has one). In one repo a redesign widened a page but left `sizes`
  as it was, so every cover was stretched from 800 to 1048 pixels while the width
  test passed.
- **A layout can break only at the narrow width.** Sizing meant for side-by-side
  columns (`min-height: 0` with `flex: 1` and `overflow: auto`) collapsed a stacked
  panel to one line, with every test green and the wide screenshot fine. At each
  viewport the specs run, check that a panel that must show its content isn't clipped
  (`scrollHeight <= clientHeight`), and keep a spec at the narrow one. Its mutation
  had to undo every class involved before it failed.

- **A hidden element can make the whole page scroll** in an app-shell layout (a
  full-height page whose panels scroll inside themselves): an absolutely positioned
  element with no positioned ancestor, such as a visually hidden file input
  (`sr-only`), is placed against the page, so the panel's clipping doesn't hold it.
  Once a panel's content is taller than the window, the page scrolls, seen only with
  the pointer over a gap between panels. Give each scrolling panel
  `position: relative`; in a spec, fill the panels past the window and assert
  `document.scrollingElement.scrollHeight <= clientHeight`. To find the element, list
  the absolutely positioned ones whose `offsetParent` is `document.body` and whose
  bottom is below `innerHeight` (clipped rows are below it too).

## Views that are switched

When views (tabs, steps) are switched by unmounting them, whatever a hidden view
registers goes with it: a menu listener, a drawing surface other code reads, a paste
handler. And what lives outside them (a message in a shared header, a selection)
stays.

- List each action reachable from more than one view (a button, a menu item, a
  shortcut) and run it from each. In one repo a "start from the comparison" button on
  the second view found no canvas to draw from, and only a spec from that view showed
  it.
- For each kind of shared state (a problem shown, a confirmation, a selection),
  decide whether a view change clears it, and test that. In the same repo a header
  message telling the person to switch tabs stayed after they had.

## Waiting and saving

- **"Nothing is shown" passes at once.** `toHaveText('')` or `toHaveCount(0)` right
  after an action checks before the work has run. Wait first for a sign the work is
  over that isn't the thing asserted (a request finished, a counter the app exposes),
  and prove it with a mutation that shows something. In one repo such a spec passed
  nine runs in ten, and failed in CI.
- **Prove something is saved in the browser by opening the app again in a new tab** of
  the same context (`context.newPage()`), not with `page.reload()`: sessionStorage
  survives a reload in the same tab, and a new tab shares localStorage but not sessionStorage
  (the HTML spec's storage rules). In one repo a reloading spec passed with the store
  switched to sessionStorage. A save on the server can be proved by a reload, and
  an app that keeps its sign-in in sessionStorage opens the new tab signed out.
- **`getByText('…')` with a string matches a substring, ignoring case, of an
  element's whole text** (Playwright 1.65's `getByText` doc), so it can match an ancestor whose text
  happens to continue with a button's label: a check that a reply was gone kept
  matching the parent card. Pass `exact: true` (whole text, case-sensitive), or count
  a scoped element, and when a locator fails
  in a way you don't expect, print what it matched (`evaluateAll(els => els.map(e =>
  e.outerHTML))`) before anything else: in one repo about six runs went to traces
  first.

## Names and environment

- **A `<fieldset>` is named by its `<legend>` only when the legend is a direct
  child** (the first one, per HTML-AAM). Wrapped in a `div` for layout, it names nothing, and in
  one repo the accessibility scan didn't report it. Find groups with
  `getByRole('group', { name })`; to put an action beside the title, use
  `aria-labelledby` on a heading row instead.
- **`devices['Desktop Chrome']` sends a Windows user agent on every OS** (and
  matching client hints; checked in Playwright 1.65's device list). Anything the app
  reads from the user agent (an OS or browser field, platform shortcuts) reads
  Windows in specs on a Mac. Assert that such a value is present, or check it
  exactly in a run that uses the real one.

## Files a test creates

Anything special a test makes in `testInfo.outputPath()` (a named pipe from
`mkfifo`, a socket) stays there after the test, and CI's upload of `test-results/`
then warns about it. Remove it in a `finally`, so a failure cleans up too, and check
with `find test-results \( -type p -o -type s \)` (pipes and sockets) after a run.

## An Electron app

- **Set `chromiumSandbox: true` in `electron.launch`:** it defaults to `false`
  (Playwright 1.65's types; on Linux, Playwright then adds `--no-sandbox`, per its
  source). Whether the sandbox starts on a Linux CI runner is unverified: if it can't,
  turn it off there only (`kit-ci:ci-github-actions`, if it's enabled, on
  runner-only workarounds).
- **Click menu items through `electronApp.evaluate`** in the main process: in one
  repo key presses never reached a macOS menu. Stub `dialog.*` the same way.
- **Cover each call between the page and the shell end to end, through the real
  IPC, and mutate its handler:** unit tests of the rules the main process applies
  can't see the wiring (the channel, the preload, the handler's registration).
- **Check a blocked navigation from the main process** (the `will-navigate` event's
  `defaultPrevented`), not by waiting on the page.
