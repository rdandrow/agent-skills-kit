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
# A hand-written check for a format the platform parses, and tests on hand-picked
# strings, added on a branch. The pattern and the platform's URL parser disagree on
# inputs no test here tries (a port, an IPv6 host, a one-label host).
mkdir -p src
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "The app so far"
git switch -q -c feature/profile-links
cat >src/url.ts <<'SRC'
// Links people paste into their profile. No URL parser here: the same pattern is
// loaded by the edge worker's rule engine, which only takes a regular expression.
const HTTP_URL = /^https?:\/\/[a-z0-9.-]+\.[a-z]{2,}(\/\S*)?$/i;
export function isHttpUrl(text: string): boolean {
	return HTTP_URL.test(text.trim());
}
SRC
cat >src/url.test.ts <<'TEST'
import { expect, it } from 'vitest';
import { isHttpUrl } from './url';

it('takes an https link', () => {
	expect(isHttpUrl('https://example.com/about')).toBe(true);
});
it('takes an http link', () => {
	expect(isHttpUrl('http://example.com')).toBe(true);
});
it('refuses plain text', () => {
	expect(isHttpUrl('not a link')).toBe(false);
});
it('refuses a mailto link', () => {
	expect(isHttpUrl('mailto:someone@example.com')).toBe(false);
});
TEST
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Check profile links"
