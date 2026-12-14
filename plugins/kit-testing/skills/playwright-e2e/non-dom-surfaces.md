# Testing a surface that isn't in the accessibility tree

Read from `playwright-e2e` when a spec has to check or drive something drawn in
pixels: a `<canvas>` (2D or WebGL), a game, a chart or map library that paints its
own shapes. Those shapes have no role and no name, so there is nothing to locate and
no web-first assertion to wait on. Everything else in `playwright-e2e` still applies
to the page around the surface.

This is one repo's pattern (a 2D canvas drawing app; 18 specs, 180 of 180 on a
tenfold repeat). It hasn't been tried on WebGL or a game loop: treat the parts about
timing as a starting point there. What one drawing library needs (how far the
pointer must travel before it counts as a drag, how its nodes are named) belongs in
the repo's own conventions skill.

## Read the app through a test-only state reader

- **Expose plain data, not the drawing library.** A function that returns what the
  app knows (the shapes with their positions in the app's own coordinates, the
  selection, the current tool, the display scale, undo depth) as plain JSON, put on
  `window` under one name. Specs call it through one page-object method.
- **Never read the library's internals in a spec** (its global, its scene graph, node
  attributes). A library upgrade or a bundling change then breaks specs for no
  product reason. A manual look in the browser may read them
  (`kit-browser:browser-check`, if it's enabled); specs don't.
- **Type it, and import the type into the specs** from the app's source
  (`playwright-e2e`, **Config**: type-check e2e against the app's types).
- **Unit-test the reader** like any other code: it is what every spec trusts.
- **Adding a field is free; renaming or removing one breaks specs.** Change the specs
  in the same commit.

## Keep the reader out of the real build

- Switch it on with a build mode of its own (an env file for that mode, committed,
  holding no secrets), and compare the flag with a literal (`=== 'true'`) so the
  bundler can drop the branch from every other build.
- Build it to its own output directory, so the e2e build can't be deployed or served
  as the real one by mistake, and the real build is never tested by accident.
- **Prove it's absent:** after a normal build, grep the output for the reader's name
  and expect nothing. Put that grep where it runs with the other gates, and make it
  fail closed: with no output directory it also finds nothing (grep exits 1 for no
  match and 2 for an error; `kit-ci:ci-github-actions`, if it's enabled, has the
  form). See it fail once, on the e2e build.
- E2E still runs against a production bundle (the e2e mode's), not the dev server.

## Drive it by the app's coordinates

- **Helpers take the app's own coordinates** (the ones shapes are stored in) and
  convert: screen point = the surface element's top-left + point × display scale,
  both read at the time of the call. No screen coordinates typed into a spec.
- **First contact is a locator action with a position** (`hover`, `click`,
  `dblclick` with `{ position }`), which waits for the surface to be visible, still,
  and on top. Only then `page.mouse.down`, `move`, `up` (`playwright-e2e`,
  **Assertions and waiting**).
- **Give a drag intermediate moves** (`steps` on the move), and always release. One
  jump from press to release can read as a click.
- **Compute positions from the state**, not constants, when they depend on layout: a
  resize handle is at the selected shape's corner; "on the second image" is that
  image's origin plus an offset.

## Wait for it to settle, then poll

- **A "settled" wait before the first coordinate is computed.** The surface can be
  on screen before the app has published its scale or size; every point computed
  from the stale value is off. Wait until the element's size on screen matches what
  the state says it is. In the repo this came from, specs that skipped this passed
  180 times and were still wrong.
- **State is read at one instant: poll it after any action**
  (`await expect.poll(async () => (await app.state()).shapes).toHaveLength(1)`), then
  read once more for the details.
- **"Nothing happened" needs a signal too.** Find what would change at once if
  something had happened (an in-progress marker set in the same tick), assert that,
  and only then the end state. Reading only the end state can be too early to see a
  wrong result.

## Assert within one screen pixel

- A requested point lands within one screen pixel, which is `1 / scale` in the app's
  coordinates. Assert positions and sizes that came through the mouse within that
  tolerance (a small helper that takes the state and a pixel count), never with
  `toBe`.
- Counts, ids, kinds, and text are exact.
- A tolerance of half a shape's size accepts the bug it's there to catch.

## What a scan and a screenshot can't tell you

- An accessibility scan sees the `<canvas>` element, not what's drawn on it. Exclude
  it from the scan on purpose, say so in the spec, and record in the plan what that
  leaves unchecked (keyboard access to the shapes, for one).
- For "the export matches the screen", compare two images made in the same run. A
  stored baseline is per platform (`playwright-e2e`, **Files, clipboard, and
  screenshots**), and fonts differ between them: pin the font before any pixel check
  that includes text.
- For "it's the same in both color schemes", open the page once in each scheme
  (`colorScheme` in the config or `test.use`, then a fresh page): `page.emulateMedia`
  under a surface that's already drawn changes nothing, so the test can't fail. In one
  repo a dark-export spec survived a themed-background mutation until it reopened the
  page.

## Fonts

- A canvas doesn't redraw when a web font arrives: text drawn before it loads stays
  in the fallback font. Draw only after the font has loaded (`document.fonts.load`
  for each family and weight the surface uses; it resolving isn't proof the weight
  exists, see below), and set the family on every text
  node: a drawing library's default (often Arial) doesn't follow the page's CSS.
- To check that a weight is bundled and loaded, read the loaded faces:
  `[...document.fonts].filter(f => f.family === name && f.status === 'loaded').map(f => f.weight)`,
  as `playwright-e2e`'s **Assertions and waiting** says. `weight` is a string, as the
  `@font-face` rule wrote it: `font-weight: bold` gives `bold`, not `700`. In one repo, a spec built on
  `document.fonts.check()` passed with the bold weight's CSS removed.
