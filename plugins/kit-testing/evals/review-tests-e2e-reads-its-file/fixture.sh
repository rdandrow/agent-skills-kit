#!/usr/bin/env bash
# Eval fixture: a small web app's profile, with the sections this plugin's skills read,
# and the few files a request in the prompt refers to.
set -euo pipefail
mkdir -p .claude docs .github/workflows tests/e2e
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A TypeScript web app (one package): a Vite front end, a small Node API, Postgres.

## Run

- **Start:** `npm run dev` (stays in the foreground)
- **Ready check:** `curl -sf http://localhost:5173/`
- **Port:** 5173
- **Status / stop:** stop the background task
- **Services:** Postgres 16 in Docker (`npm run db:up`, `npm run db:down`); tests get a throwaway database per run, prefix `app_test_`
- **Production build:** `npm run build`
- **Worktree setup:** copy `.env.example` to `.env`
- **Quirks:** none yet

## Test

- **Baseline (all gates):** `npm run check && npm test`
- **Unit / one test:** `npm test`, or `npx vitest run <file>`
- **Scoped runs:** n/a
- **E2E:** `npm run e2e` (Playwright, builds and serves on 4173)
- **Types / lint / format:** `npm run typecheck`, `npm run lint`, `npm run format:check`
- **Generated code:** n/a
- **Mutation testing:** n/a
- **Test locations:** `src/**/*.test.ts`, `tests/integration/`, `tests/e2e/`

## Plan

- **Source of work:** `docs/ROADMAP.md`
- **Picking the next item:** the first unticked item, top to bottom
- **Done when:** the item's own line says
- **Conventions skill:** n/a

## Branching

- **Base branch:** `main`
- **Branch names:** `feature/<slug>`
- **Merge method:** merge commits
- **Stacked PRs:** not used
- **PR body:** Summary, then Test plan

## Browser

- **Harness:** Playwright CLI specs in `tests/e2e/`
- **URLs / accounts:** `/`, `/contact`, `/checkout`
- **Viewports / themes:** 1280 and 390 wide, light and dark
- **Stale-build guard:** n/a
- **PR screenshots:** the kit's publish-shots.sh
- **Tool quirks:** none yet

## CI

- **Workflows:** `.github/workflows/ci.yml` runs lint, typecheck, unit tests, e2e, and Lighthouse CI on PRs
- **Required checks:** `CI`
- **Artifacts:** `playwright-report`, `lhci`
- **Lighthouse / perf budgets:** `npx lhci autorun` with `lighthouserc.json`; performance 0.9 on `/`
- **CI quirks:** none yet

## Dependencies

- **Package managers / lockfiles:** npm (`package-lock.json`)
- **Upgrade policy:** Dependabot weekly, minor and patch grouped
- **Held packages:** none
- **Tooling traps:** none yet
PROFILE
cat >docs/ROADMAP.md <<'ROADMAP'
# Roadmap

- [x] 1. Home page.
- [ ] 2. Contact page with a form.
ROADMAP
cat >.github/workflows/ci.yml <<'CI'
name: CI
on: [pull_request]
jobs:
  ci:
    name: CI
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: npm ci
      - run: npm test
CI
cat >lighthouserc.json <<'LHCI'
{"ci": {"collect": {"url": ["http://localhost:4173/"], "numberOfRuns": 3},
        "assert": {"assertions": {"categories:performance": ["error", {"minScore": 0.9}]}}}}
LHCI
cat >package.json <<'PKG'
{"name": "app", "private": true, "scripts": {"dev": "vite", "build": "vite build", "test": "vitest run", "e2e": "playwright test", "lint": "eslint .", "typecheck": "tsc --noEmit"}}
PKG
# The specs under review, so the run has something to read.
mkdir -p tests/e2e/pages src
cat >src/contact.html <<'PAGE'
<main><h1>Contact</h1><form><label>Email <input name="email" type="email" required></label>
<label>Message <textarea name="message" required></textarea></label><button>Send</button></form></main>
PAGE
cat >tests/e2e/pages/ContactPage.ts <<'PO'
import type { Locator, Page } from '@playwright/test';

export class ContactPage {
	readonly email: Locator;
	readonly message: Locator;
	readonly send: Locator;
	readonly confirmation: Locator;

	constructor(readonly page: Page) {
		this.email = page.getByLabel('Email');
		this.message = page.getByLabel('Message');
		this.send = page.getByRole('button', { name: 'Send' });
		this.confirmation = page.getByRole('status');
	}

	async open() {
		return this.page.goto('/contact');
	}
}
PO
cat >tests/e2e/contact.spec.ts <<'SPEC'
import { expect, test } from '@playwright/test';
import { ContactPage } from './pages/ContactPage';

test('sends a message', async ({ page }) => {
	const contact = new ContactPage(page);
	await contact.open();

	await contact.email.fill('a@example.com');
	await contact.message.fill('Hello');
	await contact.send.click();

	await expect(contact.confirmation).toBeVisible();
});

test('rejects an empty message', async ({ page }) => {
	const contact = new ContactPage(page);
	await contact.open();

	await contact.send.click();

	expect(await page.locator('.error').first().isVisible()).toBe(true);
});
SPEC
