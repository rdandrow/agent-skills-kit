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
If the profile is missing or those lines aren't filled in, use `kit-dev:project-profile` (if it's enabled) or ask the user. Don't guess.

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
  and traces `on-first-retry`.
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
- Lint rules for app code can misfire on fixtures: React hooks rules flag a fixture's
  `use()` callback as a hook. Scope framework lint rules to the app's source.
- **A suspiciously fast green run** (seconds, including a build) means read the log
  before trusting it: the build or the server step may not have run.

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
- Structure each test as arrange / act / assert, separated by blank lines. Titles
  describe user-visible behavior, not implementation.
- **Isolated tests.** Every test navigates and sets up for itself. Shared setup goes
  in a fixture or `beforeEach`, never in another test.
- **Data comes from the source.** Derive routes, titles, counts, and flags from the
  app's own config and content (parse frontmatter with a real parser, not regexes) and
  loop over them, so new pages get covered automatically.
- Put pure logic (classification, math, problem detection) in `support/` helpers with
  unit tests. Specs collect data and assert, without conditionals in the test body.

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
  methods (`itemLink(title)`).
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
  Measure things like `boundingBox()` or computed styles with `expect.poll` and compare
  numerically.
- **Assert that an image loaded, not just its `src`.** A wrong path keeps the
  attribute and shows a broken image. Poll `complete && naturalWidth > 0` on the
  element (`expect.poll(() => img.evaluate(...))`), after `scrollIntoViewIfNeeded()`:
  a `loading="lazy"` image below the fold never starts loading otherwise.
- **Always `await`** Playwright calls.
- Plain `expect(value)` is fine for values that aren't DOM state: HTTP responses,
  parsed files, titles you collected.
- `locator.all()` and `evaluateAll()` don't wait. Use them only once the page has
  settled, and comment why.
- Use `expect.soft` for many independent facts in one test, and pass a custom message
  when the default failure would be unclear.
- Never use `{ force: true }`.

## Before committing

Run the profile's lint, types, unit, and e2e commands. For failures or flakiness, load
`playwright-debug`. If tests changed, run `review-tests` in quick mode before committing, and in full
mode after `/code-review`.
