#!/usr/bin/env bash
# Eval fixture: a small profile with the sections kit-dev:work-step and
# kit-testing:review-tests read, and a roadmap whose second item is next.
set -euo pipefail
mkdir -p .claude docs
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A static site built with a small Node script.

## Run

- **Start:** n/a (a build script, nothing to serve)
- **Worktree setup:** n/a

## Test

- **Baseline (all gates):** `npm test`
- **Unit / one test:** `npm test`, or `node --test test/<file>`
- **Mutation testing:** n/a
- **Test locations:** `test/`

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
- [ ] 2. Add a footer with the contact link. Done when the footer shows on every page.
- [ ] 3. Add a sitemap.
ROADMAP
