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
- **Check a blocked navigation from the main process** (the `will-navigate` event's
  `defaultPrevented`), not by waiting on the page.
