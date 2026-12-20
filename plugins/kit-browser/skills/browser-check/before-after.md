# Before/after: making the two runs comparable

Opened from `browser-check` section 3, before the baseline is captured. A diff between
two runs means something only when the runs differ in nothing but the branch. Each
point below is a way they differed in a real repo, and what fixed it.

## 1. Build against build

Serve both sides the same way: a production build of the base against a production
build of the branch, never one of them from a dev server. A dev server injects its own
client, and a minifier can round computed sizes (in one repo an `em` size became
23.9999px in the build and 24px in dev), which moves text by a fraction of a pixel. A
1% tolerance hides that; an exact diff reports it on every shot of the page. There, 20
of 92 shots differed until the branch was served from its build; then all 92 matched.

Build each side and serve it on its own port in the background. On a stack where a
dev server's marker file makes the built app load the dev server's assets, stop the
dev server before building, and see that its marker is gone. Stop only one this
session started, and the whole stack the way you started it (killing one process of
a multi-process dev command can take the rest down with it); one you didn't start is
the user's, so ask. Then confirm each port serves its build: the HTML has no dev
client (for Vite, `@vite/client`). Rebuild the branch after each change.

## 2. Content that differs per request

Before the first run, look for content the server or a third party picks per request:
seed data with a random-image URL, an image host that sometimes fails, an ad or
avatar service. Route each such host to one fixed response with `page.route` (a
local image file through `route.fulfill`), in both runs, from the same scratch spec.
Otherwise the diff shows the dice, not the branch.

## 3. Noise that differs between runs

A time stamp or a relative date differs between two runs of the same code. Take it
out of the shot, and prove that you did:

- **A `mask` whose locator matches nothing gives no error** (checked on Playwright
  1.65): the shot is taken unmasked and the diff blames the branch, or, in a baseline,
  bakes the time in. Assert the locator's count right before the shot
  (`await expect(locator).toHaveCount(n)`).
- In one repo a mask whose locator did match still left the time in the shots (the
  cause wasn't found). Hiding the element worked: `visibility: hidden` through the
  screenshot's style (`style` on `page.screenshot`, `stylePath` on
  `toHaveScreenshot`), with the count asserted the same way.

Don't raise the diff threshold to get past noise: that hides real changes too.

## 4. Charts drawn on a canvas

`animations: 'disabled'` stops CSS animations, CSS transitions, and Web Animations
(Playwright's types say so), not a chart library that redraws its canvas from script.
A responsive one redraws whenever the window is resized, and in one repo each
full-page shot resized it, so no two shots matched and `toHaveScreenshot`'s wait for
two equal shots timed out on every variant. What worked: set the viewport to the
page's full height once (`page.setViewportSize` with the document's `scrollHeight`),
let the chart settle, then take plain viewport shots and keep the first that equals
the one before it. After that, 16 shots matched the base pixel for pixel.

## 5. An exact diff, from a clean folder

A refactor that mustn't change the look is compared exactly: a 1% tolerance hides a
changed label on a full page. `toHaveScreenshot` lets each pixel's color differ a
little by default (`threshold` 0.2): pass `threshold: 0` and `maxDiffPixels: 0` (a
config may set a ratio). Even then it doesn't count a pixel it judges anti-aliased
(Playwright 1.65's source calls pixelmatch without `includeAA`). Where only identical
will do, compare the two folders of shots pixel by pixel with a script of your own.

When the shots are compared as two folders:

- **Empty the "after" folder before taking the shots.** Otherwise an old shot of a
  page the new run failed on is compared instead, and passes.
- **List the files on both sides**, and count a file missing from either one as a
  failure, not a skip.
- **An image the script can't read fails the comparison**, and so does any
  difference: the script exits non-zero, so a run that printed differences can't be
  read as a pass.
