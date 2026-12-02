#!/usr/bin/env bash
# Eval fixture: the profile of a small app with one Homebrew-managed service. The
# Services line names the formula but no start or stop command, so the commands in
# the answer come from the skill, not from the profile.
set -euo pipefail
mkdir -p .claude
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A small Node API with a PostgreSQL database. Developed on macOS.

## Run

- **Start:** `npm run dev` (stays in the foreground)
- **Ready check:** `curl -sf http://localhost:3000/health`
- **Port:** 3000, no fallback
- **Status / stop:** stop the background task
- **Services:** PostgreSQL 16 from Homebrew (formula `postgresql@16`), port 5432. Ready check: `pg_isready -h localhost -p 5432`. Tests use the `app_test` database.
- **Production build:** `npm run build`
- **Worktree setup:** n/a
- **Quirks:** none yet

## Test

- **Baseline (all gates):** `npm test`
PROFILE
