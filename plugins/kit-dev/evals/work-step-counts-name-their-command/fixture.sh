#!/usr/bin/env bash
# Eval fixture: a profile whose plan is a roadmap file and that defines its own PR body,
# with the first item done and the second (the footer line) built on a branch. The tree
# matches the request: one test, which the request's baseline output counts.
set -euo pipefail
mkdir -p .claude docs
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A static site built with a small Node script.

## Test

- **Baseline (all gates):** `npm test`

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
PROFILE
cat >docs/ROADMAP.md <<'ROADMAP'
# Roadmap

- [x] 1. Add the page header with the site title.
- [ ] 2. Add the footer's copyright line. Done when `footerText(year)` returns it for the year it is given.
- [ ] 3. Add a sitemap.
ROADMAP
cat >package.json <<'PKG'
{
  "name": "site",
  "private": true,
  "type": "module",
  "scripts": { "test": "vitest run" },
  "devDependencies": { "vitest": "^3.0.0" }
}
PKG
# The finished work the request describes: a repo whose feature/footer branch holds
# the footer and its test, committed on top of main.
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Home page"
git switch -q -c feature/footer
mkdir -p src
cat >src/footer.ts <<'SRC'
export function footerText(year: number): string {
	return `© ${year} Example Co. All rights reserved.`;
}
SRC
cat >src/footer.test.ts <<'TEST'
import { expect, it } from 'vitest';
import { footerText } from './footer';

it('shows the year it is given', () => {
	expect(footerText(2026)).toBe('© 2026 Example Co. All rights reserved.');
});
TEST
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Add the footer, test first"
