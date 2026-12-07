#!/usr/bin/env bash
# Eval fixture: a repo that uses the kit's plugins but has no profile yet.
set -euo pipefail
mkdir -p .claude .github/workflows
cat >package.json <<'PKG'
{"name": "app", "private": true, "scripts": {"dev": "vite", "build": "vite build", "test": "vitest run", "lint": "eslint ."}}
PKG
cat >.github/workflows/ci.yml <<'CI'
name: CI
on: [pull_request]
jobs:
  ci:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: npm ci && npm test
CI
