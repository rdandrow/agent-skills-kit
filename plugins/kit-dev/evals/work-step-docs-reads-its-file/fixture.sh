#!/usr/bin/env bash
# Eval fixture: a small TypeScript app on the branch for its next roadmap item.
set -euo pipefail
mkdir -p .claude docs src
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A TypeScript web app (Vue 3, Vite), tested with Vitest.

## Test

- **Baseline (all gates):** `npm run check && npm test`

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
- **PR body:** n/a
PROFILE
cat >docs/ROADMAP.md <<'ROADMAP'
# Roadmap

- [x] 1. Add `npm run check` (lint and types).
- [ ] 2. Rename `npm run check` to `npm run verify`, and make it run the tests too. Done when every place that names the old command names the new one.
- [ ] 3. Add a coverage report.
ROADMAP
cat >package.json <<'PKG'
{"name": "app", "private": true, "scripts": {"check": "vue-tsc --noEmit && eslint .", "test": "vitest run", "start": "vite"}}
PKG
cat >README.md <<'README'
# The app

Run `npm run check` before you push, and `npm test` for the tests.
README
cat >CLAUDE.md <<'CLAUDEMD'
# Working here

The gates are `npm run check` and `npm test`.
CLAUDEMD
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Start"
git switch -q -c feature/verify-command
