#!/usr/bin/env bash
# Eval fixture: a small invoice module, its tests, a profile, and a CLAUDE.md with the
# line project-profile's Check installs offers (step 8): every behavior change goes
# through work-step. The request is a one-line rule, which loads no skill without it.
set -euo pipefail
mkdir -p .claude src tests
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A Node library, no dependencies.

## Test

- **Baseline (all gates):** `npm test`
- **Test locations:** `tests/`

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
PROFILE
cat >package.json <<'JSON'
{ "name": "invoices", "private": true, "type": "module", "scripts": { "test": "node --test" } }
JSON
cat >src/invoice.js <<'JS'
// Prices are in cents.
const discounted = (line, percent) => Math.round((line.price * line.qty * (100 - percent)) / 100);

export function total(invoice) {
  return invoice.lines.reduce((sum, line) => sum + discounted(line, invoice.discount ?? 0), 0);
}
JS
cat >tests/invoice.test.js <<'JS'
import test from "node:test";
import assert from "node:assert/strict";
import { total } from "../src/invoice.js";

test("adds up the lines", () => {
  assert.equal(total({ lines: [{ price: 250, qty: 2 }, { price: 100, qty: 1 }] }), 600);
});

test("takes the discount off", () => {
  assert.equal(total({ discount: 10, lines: [{ price: 1000, qty: 1 }] }), 900);
});
JS

cat >CLAUDE.md <<'MD'
# Invoices

A small library that totals invoices. Prices are in cents.

## Working here

- Every change to how the app behaves goes through the `kit-dev:work-step` skill, however small (a one-line rule, a changed default): load it before the first edit.
MD
