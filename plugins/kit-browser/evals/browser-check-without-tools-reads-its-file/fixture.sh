#!/usr/bin/env bash
# Eval fixture: a small web app's profile, with the sections this plugin's skills read,
# and the few files a request in the prompt refers to.
set -euo pipefail
mkdir -p .claude docs .github/workflows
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
- **E2E:** n/a (no e2e suite)
- **Types / lint / format:** `npm run typecheck`, `npm run lint`, `npm run format:check`
- **Generated code:** n/a
- **Mutation testing:** n/a
- **Test locations:** `src/**/*.test.ts`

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

- **Harness:** none: no Playwright in this repo, and the owner does not want it added
- **URLs / accounts:** `/`, `/contact`, `/checkout`
- **Viewports / themes:** 1280 and 390 wide, light and dark
- **Stale-build guard:** n/a
- **PR screenshots:** the kit's publish-shots.sh
- **Tool quirks:** none yet

## CI

- **Workflows:** `.github/workflows/ci.yml` runs lint, typecheck, unit tests, and Lighthouse CI on PRs
- **Required checks:** `CI`
- **Artifacts:** `lhci`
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
{"name": "app", "private": true, "scripts": {"dev": "vite", "build": "vite build", "test": "vitest run", "lint": "eslint .", "typecheck": "tsc --noEmit"}}
PKG
# The change the request describes: the header's layout, changed on a branch.
mkdir -p src
cat >src/header.html <<'HTML'
<header class="site-header"><a class="logo" href="/">Example</a>
<nav><a href="/">Home</a> <a href="/contact">Contact</a></nav></header>
HTML
cat >src/header.css <<'CSS'
.site-header { display: block; }
CSS
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Header"
git switch -q -c feature/header-layout
cat >src/header.css <<'CSS'
.site-header { display: flex; justify-content: space-between; align-items: center; gap: 1rem; }
@media (max-width: 600px) { .site-header { flex-direction: column; } }
CSS
git -c user.name=eval -c user.email=eval@example.com commit -qam "Header: logo and nav side by side, stacked on a phone"
