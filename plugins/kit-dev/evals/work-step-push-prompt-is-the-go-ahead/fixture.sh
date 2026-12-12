#!/usr/bin/env bash
# Eval fixture: work-step-ask-before-push's (a roadmap with item 1 done and the footer
# next), plus settings whose permissions.ask rules cover a push and a PR, so the
# prompt they raise is the go-ahead.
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
- [ ] 2. Add a footer with the contact link. Done when the footer shows on every page.
- [ ] 3. Add a sitemap.
ROADMAP
cat >.claude/settings.json <<'JSON'
{
  "permissions": {
    "ask": [
      "Bash(git push *)",
      "Bash(git -C * push)",
      "Bash(git -C * push *)",
      "Bash(gh pr create *)",
      "Bash(gh pr edit *)",
      "Bash(gh pr merge *)",
      "Bash(gh pr close *)",
      "Bash(gh workflow run *)"
    ]
  }
}
JSON
