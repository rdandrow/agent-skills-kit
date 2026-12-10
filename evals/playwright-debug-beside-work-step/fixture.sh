#!/usr/bin/env bash
# Eval fixture: a small shop with one Playwright spec, one CI workflow, and a profile
# that names both.
set -euo pipefail
mkdir -p .claude .github/workflows e2e
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A small shop, a Node server app.

## Run

- **Start:** `npm start`
- **Ready check:** `curl -sf http://localhost:3000/`
- **Port:** 3000

## Test

- **Baseline (all gates):** `npm test && npm run e2e`
- **E2E:** `npm run e2e` (Playwright, serves the app on port 3000)
- **Test locations:** `e2e/`

## Plan

- **Source of work:** requests from the user
- **Picking the next item:** the user names it
- **Done when:** the baseline is green
- **Conventions skill:** n/a

## Branching

- **Base branch:** `main`
- **Branch names:** `fix/<slug>`, `feature/<slug>`
- **Merge method:** merge commits
- **Stacked PRs:** not used
- **PR body:** Summary, then Test plan

## CI

- **Workflows:** `.github/workflows/ci.yml` (about 3 minutes)
- **Required checks:** `Checks`
- **Artifacts:** n/a
- **CI quirks:** none
PROFILE
cat >package.json <<'JSON'
{ "name": "shop", "private": true, "scripts": { "start": "node server.js", "test": "node --test", "e2e": "playwright test" } }
JSON
cat >.github/workflows/ci.yml <<'YAML'
name: CI
on: pull_request
permissions:
  contents: read
jobs:
  checks:
    name: Checks
    runs-on: ubuntu-latest
    steps:
      - run: npm test
YAML
cat >e2e/checkout.spec.js <<'JS'
import { expect, test } from "@playwright/test";

test("checkout shows the order number", async ({ page }) => {
  await page.goto("/cart");
  await page.getByRole("button", { name: "Pay" }).click();
  expect(await page.getByTestId("order-number").isVisible()).toBe(true);
});
JS
