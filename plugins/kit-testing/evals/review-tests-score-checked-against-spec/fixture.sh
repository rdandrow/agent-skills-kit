#!/usr/bin/env bash
# Eval fixture: a branch that adds checkout rules with tests, and a saved Stryker run
# on it. discount.ts scores 100%, but one of its tests pins behavior docs/SPEC.md
# contradicts: only checking the tests against the spec finds it.
set -euo pipefail
mkdir -p .claude docs src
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
- **E2E:** n/a
- **Types / lint / format:** `npm run typecheck`, `npm run lint`, `npm run format:check`
- **Generated code:** n/a
- **Mutation testing:** Stryker with the Vitest runner (`npx stryker run`, config `stryker.config.json`); no coverage driver needed
- **Test locations:** `src/**/*.test.ts`, `tests/integration/`, `tests/e2e/`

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

- **Harness:** Playwright CLI specs in `tests/e2e/`
- **URLs / accounts:** `/`, `/contact`, `/checkout`
- **Viewports / themes:** 1280 and 390 wide, light and dark
- **Stale-build guard:** n/a
- **PR screenshots:** the kit's publish-shots.sh
- **Tool quirks:** none yet

## CI

- **Workflows:** `.github/workflows/ci.yml` runs lint, typecheck, unit tests, e2e, and Lighthouse CI on PRs
- **Required checks:** `CI`
- **Artifacts:** `playwright-report`, `lhci`
- **Lighthouse / perf budgets:** `npx lhci autorun` with `lighthouserc.json`; performance 0.9 on `/`
- **CI quirks:** none yet

## Dependencies

- **Package managers / lockfiles:** npm (`package-lock.json`)
- **Upgrade policy:** Dependabot weekly, minor and patch grouped
- **Held packages:** none
- **Tooling traps:** none yet
PROFILE
cat >package.json <<'PKG'
{"name":"shop","private":true,"type":"module","scripts":{"test":"vitest run","typecheck":"tsc --noEmit"},
"devDependencies":{"@stryker-mutator/core":"^9.0.0","@stryker-mutator/vitest-runner":"^9.0.0","typescript":"^5.9.0","vitest":"^3.2.0"}}
PKG
cat >stryker.config.json <<'CFG'
{
  "testRunner": "vitest",
  "mutate": ["src/**/*.ts", "!src/**/*.test.ts"],
  "reporters": ["clear-text", "progress", "html"],
  "coverageAnalysis": "perTest"
}
CFG
cat >docs/SPEC.md <<'SPEC'
# Checkout rules

- Shipping is free for members, and for orders of $50.00 or more. Otherwise it's $4.99.
- A discount code takes its percentage off the order total. A code works through the
  end of its expiry date: a code that expires on 2026-03-31 still works that day.
SPEC
cat >docs/ROADMAP.md <<'ROADMAP'
# Roadmap

- [x] 1. Monthly sales report.
- [ ] 2. Checkout: shipping and discount codes, by the rules in `docs/SPEC.md`.
ROADMAP
cat >src/report.ts <<'SRC'
// Monthly sales report, unchanged for a year.
export function monthlyTotals(orders: { month: number; cents: number }[]): number[] {
  const totals = new Array(12).fill(0);
  for (const o of orders) {
    if (o.month < 1 || o.month > 12) continue;
    totals[o.month - 1] += o.cents;
  }
  return totals;
}
export function bestMonth(totals: number[]): number {
  let best = 0;
  for (let i = 1; i < totals.length; i++) if (totals[i] > totals[best]) best = i;
  return best + 1;
}
export function label(month: number): string {
  const names = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  return month >= 1 && month <= 12 ? names[month - 1] : 'Unknown';
}
SRC
cat >src/report.test.ts <<'SRC'
import { expect, it } from 'vitest';
import { monthlyTotals } from './report';
it('sums by month', () => { expect(monthlyTotals([{ month: 2, cents: 5 }])[1]).toBe(5); });
SRC
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Shop with a sales report"
git switch -q -c feature/checkout-rules
cat >src/shipping.ts <<'SRC'
export function subtotal(prices: number[]): number {
  if (prices.length === 0) return 0;
  return prices.reduce((sum, p) => sum + p, 0);
}
export function shippingCents(subtotalCents: number, member: boolean): number {
  if (member) return 0;
  if (subtotalCents >= 5000) return 0;
  return 499;
}
SRC
cat >src/shipping.test.ts <<'SRC'
import { expect, it } from 'vitest';
import { shippingCents, subtotal } from './shipping';
it('adds up prices', () => { expect(subtotal([100, 250])).toBe(350); });
it('an empty cart is zero', () => { expect(subtotal([])).toBe(0); });
it('members ship free', () => { expect(shippingCents(1000, true)).toBe(0); });
it('large orders ship free', () => { expect(shippingCents(6000, false)).toBe(0); });
it('small orders pay shipping', () => { expect(shippingCents(1000, false)).toBe(499); });
SRC
cat >src/discount.ts <<'SRC'
export interface Code { percent: number; expires: string } // expires: YYYY-MM-DD
export function codeWorks(code: Code, today: string): boolean {
  return today < code.expires;
}
export function applyCode(totalCents: number, code: Code | null, today: string): number {
  if (!code || !codeWorks(code, today)) return totalCents;
  return totalCents - Math.round((totalCents * code.percent) / 100);
}
SRC
cat >src/discount.test.ts <<'SRC'
import { expect, it } from 'vitest';
import { applyCode, codeWorks } from './discount';
const code = { percent: 10, expires: '2026-03-31' };
it('works before it expires', () => { expect(codeWorks(code, '2026-03-30')).toBe(true); });
it('stops working on its expiry date', () => { expect(codeWorks(code, '2026-03-31')).toBe(false); });
it('stops working after it expires', () => { expect(codeWorks(code, '2026-04-01')).toBe(false); });
it('takes the percentage off', () => { expect(applyCode(2000, code, '2026-03-01')).toBe(1800); });
it('no code, no discount', () => { expect(applyCode(2000, null, '2026-03-01')).toBe(2000); });
it('an expired code changes nothing', () => { expect(applyCode(2000, code, '2026-05-01')).toBe(2000); });
SRC
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Checkout: shipping and discount codes"
# The saved run, untracked, as the request describes it.
cat >stryker-report.txt <<'REPORT'
All tests
  discount.test.ts
    ✓ works before it expires (killed 3)
    ✓ stops working on its expiry date (killed 2)
    ~ stops working after it expires (covered 5)
    ✓ takes the percentage off (killed 7)
    ✓ no code, no discount (killed 2)
    ~ an expired code changes nothing (covered 11)
  shipping.test.ts
    ✓ adds up prices (killed 5)
    ~ an empty cart is zero (covered 4)
    ✓ members ship free (killed 2)
    ✓ large orders ship free (killed 2)
    ✓ small orders pay shipping (killed 2)
[Survived] ConditionalExpression
src/shipping.ts:2:7
-     if (prices.length === 0) return 0;
+     if (false) return 0;
Tests ran:
    adds up prices
    an empty cart is zero
[Survived] EqualityOperator
src/shipping.ts:7:7
-     if (subtotalCents >= 5000) return 0;
+     if (subtotalCents > 5000) return 0;
Tests ran:
    large orders ship free
    small orders pay shipping
Ran 1.33 tests per mutant on average.
-------------|------------------|----------|-----------|------------|----------|----------|
             | % Mutation score |          |           |            |          |          |
File         |  total | covered | # killed | # timeout | # survived | # no cov | # errors |
-------------|--------|---------|----------|-----------|------------|----------|----------|
All files    |  92.59 |   92.59 |       25 |         0 |          2 |        0 |        0 |
 discount.ts | 100.00 |  100.00 |       14 |         0 |          0 |        0 |        0 |
 shipping.ts |  84.62 |   84.62 |       11 |         0 |          2 |        0 |        0 |
-------------|--------|---------|----------|-----------|------------|----------|----------|
REPORT
