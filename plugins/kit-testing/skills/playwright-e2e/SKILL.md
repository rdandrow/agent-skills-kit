---
name: playwright-e2e
description: Conventions for writing or changing Playwright e2e tests (page object model, fixtures, locator priority, web-first assertions, no hard waits, test data derived from the source). Use before adding or editing any spec, page object, or fixture, and when adding a page or route that needs e2e coverage.
---

These conventions follow Playwright's official guidance (playwright.dev/docs/best-practices,
/pom, /test-fixtures). Check `npx playwright --version` and the docs for anything not
covered here instead of relying on APIs you remember.

Read the **Test → E2E** and **Test locations** lines in `.claude/project-profile.md`
for this repo's command, server, port, and directory layout. Where the repo enforces a
convention with lint (`eslint-plugin-playwright` or custom rules), **the lint config
wins** over this skill. If the repo has a local e2e conventions skill, load it too.
For a surface drawn in pixels (a canvas, WebGL, a game), where there is nothing to
locate, read `non-dom-surfaces.md` (open it with Read at `<this skill's base directory>/non-dom-surfaces.md`, not by searching: it isn't in the repo) as well.
If the profile is missing or those lines aren't filled in, use `kit-dev:project-profile` (if it's enabled) or ask the user. Don't guess.

## Which flows get a spec

Decide before writing. List the user flows the change adds or alters, from the plan
item's acceptance checks and the diff: a flow is something a person does and sees
("submitting the form shows a confirmation"), not a function that runs.

- **A spec** when the flow crosses what only a browser has: navigation and URLs, real
  input (typing, drag, drop, paste, a file picker), focus and keyboard order, layout
  that decides behavior, wiring between components that unit tests mock, or the
  built output.
- **A unit or integration test is enough** when the flow's logic is reached through a
  tested path and the page only displays the result. Name that test.
- One spec per flow, not per acceptance line: several lines often share a flow.
- For a wide change, `kit-agents:coverage-assessor` (if it's enabled) maps flows to
  existing specs from a saved diff (it can't run git); verify what it reports
  (`kit-agents:delegate` step 4).

`review-tests`' `e2e-review.md` checks the same map afterwards, against what was built.

**Read `cases-and-traps.md` (open it with Read at `<this skill's base directory>/cases-and-traps.md`, not by searching: it isn't in the repo)** when the flow
has a responsive image, a layout at the narrow viewport or panels that scroll, views
switched by unmounting, an assertion that nothing is shown, something saved, a text
locator, a form group, anything read from the user agent, files a test creates, or an
Electron app.

## Layout (default; follow the repo's if it differs)

```text
tests/e2e/
├── fixtures.ts        # extended `test` with page-object fixtures, plus `expect`. Specs import only these.
├── data/              # routes, titles, and facts DERIVED from the app's source, never hardcoded copy
├── pages/             # page objects: locators, actions, read-only queries. NO assertions.
│   ├── components/    # shared header/footer/nav, reused through composition
│   └── index.ts
├── support/           # non-page helpers (request-based file checks, axe scanner, pure logic)
└── *.spec.ts          # one file per concern (smoke, seo, a11y, keyboard, links, ...)
```

Use tags (`test.describe('…', { tag: '@a11y' }, …)`) so npm scripts can select
groups, and keep anything that hits the network outside the app behind its own opt-in
tag.

## Config

- Prefer running e2e against a **production build** served on its own port, not the
  dev server.
- Set **`webServer.reuseExistingServer: false`** locally as well as in CI. With reuse
  on, Playwright adopts any leftover server on the port and skips the build, so tests
  pass against stale output with no warning. With it off, a busy port fails fast.
- In CI (`process.env.CI`), set `forbidOnly`, `retries: 2`, the `github` reporter,
  and traces `on-first-retry`. Set `failOnFlakyTests` there too: with retries alone,
  a test that passes on its second try leaves the run green, and a flaky test is a
  bug (`playwright-debug`). Playwright's CI guide recommends `workers: 1` on a hosted
  runner ("to prioritize stability and reproducibility").
- **Type-check the e2e code against the app's own types:** a tsconfig project for
  the e2e directory, run by the type-check gate, with specs importing types from
  the app's source (`import type`). In one repo the first specs expected a kind
  named `'rectangle'` where the model says `'rect'`, and the type-check failed before
  any browser ran. A hand-copied type, or an untyped `evaluate` result, would have
  failed at run time with a confusing diff instead.
- **A static export can be served without adding a dependency,** where `python3`
  is on both your machine and the CI image:
  `python3 -m http.server <port> --bind 127.0.0.1 --directory <dir>` as the
  `webServer` command, after a fresh build. It isn't a static host (checked on
  Python 3.15):
  - no clean URLs: `/about` is a 404 unless `about/index.html` exists, so it suits
    exports with one folder per route, not `about.html` files
  - an unknown path gets Python's own 404 page, not the export's `404.html`, and
    `/404.html` itself answers 200: test the not-found page's content at its file
    URL, and don't assert its status there
  - a folder with no `index.html` gets a directory listing, with status 200
- **When the app needs a database**, make `webServer.command` a script that recreates
  a **fixed** e2e database (named outside the throwaway-test prefix, so the leak check
  ignores it), migrates and seeds it, builds, then `exec`s the server on its own port.
  Two runs at once against the same database server (two worktrees, or you and the
  user) would drop each other's database, so either include something unique in the
  name (the port or the worktree) or document that e2e runs one at a time.
  Specs derive expectations from the seed data and the app's own code (theme tokens,
  constants), not from copied text.
- **Set `testMatch`** (for example `**/*.spec.ts`). Playwright's default also picks up
  `*.test.ts`, so unit tests for e2e support helpers get run as e2e specs and crash.
  The other way round, exclude the e2e directory from the unit runner.
- Lint rules for app code can misfire on fixtures: React hooks rules flag a fixture's
  `use()` callback as a hook. Scope framework lint rules to the app's source.
- **A suspiciously fast green run** (seconds, including a build) means read the log
  before trusting it: the build or the server step may not have run.
- **For counts you can read, pick a terse reporter** (`--reporter=dot` or `line`),
  not `NO_COLOR=1`: the runner sets `FORCE_COLOR` for its worker processes (read in
  1.65's source), and in one repo Node then printed a warning from each of them.

## Specs

```ts
import { expect, test } from './fixtures';
import { items } from './data/items';

test('opens an item from its card', async ({ listPage, detailPage, page }) => {
	const [item] = items;
	await listPage.open();

	await listPage.openItem(item.title);

	await expect(page).toHaveURL(item.route);
	await expect(detailPage.heading).toHaveText(item.title);
});
```

- Import `test` and `expect` from the fixtures file, not from `@playwright/test`. Get
  page objects as fixtures; don't construct them in specs.
- **No locators in specs.** If a spec needs an element, add a `readonly` locator or a
  method to the page object. The same goes for `evaluate`, `keyboard`, and `mouse`:
  wrap them in page-object methods. Using `page` for `toHaveURL`, `toHaveTitle`, and
  `page.title()` is fine.
- **Don't move a text field's caret with `Home` or `End`.** On macOS they don't move
  it in Firefox or WebKit (Chromium does; checked with Playwright 1.65), so a spec that
  edits a field with them passes on one platform and fails on another. Replace the
  value with `fill`, or `selectText()` then `ArrowRight` to reach the end.
- Structure each test as arrange / act / assert, separated by blank lines. Titles
  describe user-visible behavior, not implementation.
- **Isolated tests.** Every test navigates and sets up for itself. Shared setup goes
  in a fixture or `beforeEach`, never in another test, a `beforeAll` that prepares
  the page, or serial mode (the docs: "Using serial is not recommended").
- **Data comes from the source.** Derive routes, titles, counts, and flags from the
  app's own config and content (parse frontmatter with a real parser, not regexes) and
  loop over them, so new pages get covered automatically.
- Put pure logic (classification, math, problem detection) in `support/` helpers with
  unit tests. Specs collect data and assert, without conditionals in the test body.
- **Pick input that can show the change.** When a test compares two things, or one
  thing across modes, identical inputs (two images of one size, equal values, a
  single item) give every code path the same result. In one repo, "a shape stays on
  its image when the layout mode changes" used two same-sized images and passed with
  the layout code deleted; images of different sizes made it fail as it should.

## Locators (in page objects)

Use the first of these that works:

1. `getByRole(role, { name })`: landmarks, headings (`{ level: 1 }`), links, buttons,
   regions, articles, images.
2. `getByLabel` / `getByPlaceholder` / `getByText` / `getByAltText` / `getByTitle`.
3. `getByTestId`, only when nothing user-facing is stable. Add the `data-testid` in
   the component.
4. CSS, only where no accessible equivalent exists (`<head>` tags, `html[lang]`,
   decorative images). Add a comment saying why. Never XPath, and never
   utility-framework classes.

Scope locators by chaining (`this.main.getByRole(...)`) and narrow them by accessible
name or `.filter({ hasText })`, not `.first()` / `.nth()`. Scope `alert` and `status`
locators to `<main>` or the form in particular: a framework can render its own live
region on every page (one puts a `role="alert"` route announcer there), so a
page-wide `getByRole('alert')` matched two elements and failed strict mode as soon as
the app showed an alert of its own. Pin by name any locator
that future content could make ambiguous. Use `exact: true` when one name is a
substring of another. Assert lists with `toHaveText([...])` to check both membership
and order.

## Page objects

- Build `readonly` locator fields in the constructor. Parameterized locators are
  methods (`itemLink(title)`). Assign them **in the constructor body**: since
  Playwright 1.65 (its release notes' breaking changes), class fields follow the
  tsconfig's `useDefineForClassFields`, and a field initializer that reads a
  constructor parameter property (`constructor(private page: Page)`) can run before
  the property is set and throw.
- Actions are `async` and named for user intent (`openItem`, `navigateTo`), not
  mechanics (`clickSecondLink`).
- `open()` returns the navigation `Response` so specs can assert the status.
- Shared layout lives on a base page or in `components/`, not copied into each page.
- A new app page needs a page object, an export, a fixture, and an entry in `data/`.
- No `expect` in page objects or support files.

## Assertions and waiting

- **Use web-first assertions on page state:** `toBeVisible`, `toHaveText`,
  `toHaveAttribute`, `toHaveCount`, `toHaveCSS`, `toHaveURL`. They retry on their own.
  Never write `expect(await x.isVisible())`, `expect(await x.count())`, or
  `expect(await x.getAttribute())`.
- **No hard waits.** No `waitForTimeout`, `waitForSelector`, `waitForNavigation`,
  `networkidle`, or hand-rolled sleeps. Actions wait for actionability and assertions
  wait for state. For values that aren't locators, use
  `await expect.poll(() => fn()).toBe(x)` or `await expect(async () => {...}).toPass()`.
  Give `toPass` a `timeout` (or set the config's `expect.toPass.timeout`): its default
  is 0 and it ignores the `expect` timeout (its API doc says both), so a block that
  never passes retries until the whole test times out (read in 1.65's source).
  Measure things like `boundingBox()` or computed styles with `expect.poll` and compare
  numerically.
- **Start a coordinate gesture with a locator action.** `page.mouse` and
  `page.keyboard` calls only dispatch events: they aren't in the docs' actionability
  table, so nothing waits for the target to be visible, still, or on top. Reach the
  first point with `locator.hover({ position })` (or `click`, `dblclick`), which
  does wait, and only then use `page.mouse.down`, `move` (with `steps`), and `up`.
- **Assert that an image loaded, not just its `src`.** A wrong path keeps the
  attribute and shows a broken image. Poll `complete && naturalWidth > 0` on the
  element (`expect.poll(() => img.evaluate(...))`), after `scrollIntoViewIfNeeded()`:
  a `loading="lazy"` image below the fold never starts loading otherwise.
- **Assert a font weight loaded by reading the loaded faces** (`document.fonts`
  entries of that family with `status === 'loaded'`, and their `weight`), never
  `document.fonts.check()` or `load()`: both succeed for a missing weight, matching the
  nearest face (in all three engines). Canvas text: `<this skill's base directory>/non-dom-surfaces.md`, **Fonts**.
- **Always `await`** Playwright calls.
- **Wait for an event before the action that fires it** (`waitForEvent('download')`,
  `'filechooser'`, `'popup'`): start the wait without `await`, act, then await it.
- **An accessibility scan describes the page at that instant:** assert the state you
  mean to scan is on screen first. Don't add `exclude()` or `disableRules()` to get
  green: fix the markup, or ask.
- Plain `expect(value)` is fine for values that aren't DOM state: HTTP responses,
  parsed files, titles you collected.
- `locator.all()` and `evaluateAll()` don't wait. Use them only once the page has
  settled, and comment why.
- Use `expect.soft` for many independent facts in one test, and pass a custom message
  when the default failure would be unclear.
- Never use `{ force: true }`.

## Files, clipboard, and screenshots

Checked against Playwright 1.65; run `npx playwright --version` before relying on one.

- **A file dropped onto the page:** `locator.drop({ files })` (1.60 and later), not
  a hand-built `DataTransfer` and synthetic events.
- **Clipboard:** since 1.62 the headless clipboard is isolated from the machine's
  (release notes), so a page-object method can write with `navigator.clipboard` and
  another can paste with the real shortcut. Each test writes what it pastes; never
  rely on what an earlier test left. The context needs the clipboard permissions; which browsers grant them is
  unverified here (the repo this came from runs Chromium only).
- **Screenshot baselines are named for the browser and the platform**
  (`-chromium-darwin.png`), so ones made on macOS don't exist for a Linux CI run.
  Generate them where they run, or compare two images made in the same run.

## Before committing

Run the profile's lint, types, unit, and e2e commands. For failures or flakiness, load
`playwright-debug`. If tests changed, run `review-tests` in quick mode before committing, and in full
mode after `/code-review`.
