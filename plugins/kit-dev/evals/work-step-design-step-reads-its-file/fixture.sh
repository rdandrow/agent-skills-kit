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

- [x] 1. Accept payments through the provider's hosted checkout.
- [ ] 2. Write `docs/design/webhooks.md`: how the app will verify the provider's webhooks (which signature scheme it uses, how its signing keys rotate, what a replayed event looks like), and which later items depend on it. Done when the page answers each question with its evidence.
- [ ] 3. Receive payment webhooks.
ROADMAP
cat >package.json <<'PKG'
{"name": "app", "private": true, "scripts": {"check": "vue-tsc --noEmit && eslint .", "test": "vitest run", "start": "vite"}}
PKG
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Start"
git switch -q -c feature/webhooks-design
