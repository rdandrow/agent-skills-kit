---
name: lighthouse-ci
description: Run, read, and change a repo's Lighthouse CI gate (lighthouserc): score and audit budgets, single-page runs, reading reports, score variance. Use when lhci fails locally or in CI, when a page or asset change might affect performance, accessibility, SEO, or best practices, or before touching a budget or assertion.
---

Read **CI → Lighthouse / perf budgets** in `.claude/project-profile.md` for this repo's
command, config file, port, budgets, page list, and exceptions. If the profile is missing or that line isn't filled in, use `kit-dev:project-profile` (if it's enabled) or ask the user. Don't guess.

Lighthouse CI should audit the **production build**, never the dev server, and assert on
the **median** of several runs (usually 3). A single run is a hint, not a verdict.

## Budgets: never relax them silently

**Tightening is welcome. Loosening needs the user's agreement**, plus a written reason in
three places: a comment in the config, the PR body, and the repo's testing doc if it has
one. Useful tightenings beyond category scores:

- `color-contrast` as an error: one AA failure alone can still score 0.95 for a11y.
- `errors-in-console` as an error: one console error can still score 0.96 for best
  practices.
- Core Web Vitals (LCP ≤ 2.5 s, CLS ≤ 0.1, TBT ≤ 200 ms) as warnings.

**With `collect.staticDistDir` and no `url` list, check which pages are audited.**
Autodiscovery has two quiet limits (read from `@lhci/cli` 0.16's source):

- It stops at **5 pages** (`maxAutodiscoverUrls`, default 5). Set it to `0` for no
  limit. One static site had 9 pages, and the run reported "Checking assertions
  against 5 URL(s)" with no warning, so four pages were never audited.
- It looks only **2 folders deep** (`staticDirFileDiscoveryDepth`, default 2), and
  skips folders with a `.` in their name. Raise it for deeper routes.

After a run, check the log's "against N URL(s)" against the pages you expect.

**Pages that are `noindex` by design** (a 404 page) can turn off `categories:seo`
while keeping the individual SEO audits as errors. Autodiscovery picks up a static
export's 404 pages like any other page, so they need this. The way to give some
pages their own rules is `assertMatrix`, a list of entries each with a
`matchingUrlPattern`:

- `assertMatrix` **replaces** the top-level `assertions` and `preset`: lhci refuses a
  config with both ("Cannot use assertMatrix with other options"). Move the main
  budgets into an entry.
- The pattern is a regular expression tested against the whole URL, **unanchored**.
  Write the main entry as "everything except the 404 pages", anchored at both ends:
  `^(?!.*/404\.html$).*$`. Without the anchors, a negative lookahead matches every
  URL, the 404 pages included.
- Never write it as a list of the pages you have today: **a URL that matches no
  entry gets no assertions at all**, so a page added later would pass unbudgeted.

A missing favicon failed `errors-in-console` on every page in one repo (the
browser's `/favicon.ico` request 404s; unverified beyond that repo).

## Run it

```sh
<profile's lhci command>                     # full gate, the same way CI runs it
CI=1 <profile's lhci command>                # CI env
# Quick look at one page (one run, so no median; not the gate):
<build> && npx lhci autorun --collect.numberOfRuns=1 --collect.url=http://localhost:<port>/<path>
```

Before it runs, make sure that:

- **The port is free.** Otherwise LHCI audits whatever stale server is answering. If
  you started that server, stop it. If you didn't, ask.
- **The build exists and is current.**
- **A Chrome is available.** Prefer Playwright's Chromium (`CHROME_PATH`), so e2e and
  Lighthouse test the same browser.

A good config checks all three and refuses to run with a clear message.

## Read the results

- Terminal: each failing assertion prints `✘ <audit> failure` with expected vs.
  found and the URL. Warnings print `⚠️`.
- `.lighthouseci/**/manifest.json` has one entry per run (`url`, `summary`,
  `isRepresentativeRun` for the median, and `htmlPath` / `jsonPath`).
- Pull one audit from a JSON report:
  `node -e "const r=require('<path>.report.json'); console.log(r.audits['largest-contentful-paint'])"`.
- In CI, download the report artifact:
  `gh run download <run-id> -n <artifact> -D "$SCRATCH/lh"` (`$SCRATCH` is this
  session's scratchpad directory, or a `mktemp -d` if there isn't one, its path written
  into each command since a variable doesn't outlive one; never an empty string).

## Variance

CI runners are slower and noisier than a laptop. Simulated throttling makes scores
mostly CPU-independent, but a page close to a budget can still flip. When CI fails
and local passes, compare the failing metric across all runs first. A real regression
shows in every run; noise shows in one.

Never "fix" a flaky budget by adding runs, lowering the score, or re-running until
green. Find what moved (the LCP element, render-blocking CSS, image weight, a layout
shift) and fix that.

## Prove an assertion can fail (mutation check)

Mutate the site, not the config. Use a single run for speed, then restore from a saved
copy (not `git checkout -- <file>`):

| Mutation | Expected failure |
|---|---|
| an accent color below 4.5:1 contrast | `color-contrast` |
| `noindex` on a normal page | `categories.seo` on that page |
| "click here" link text | `link-text` |
| a ~1.5 s main-thread block in an inline script | `categories.performance`, plus LCP and TBT warnings |
| `console.error('x')` in an inline script | `errors-in-console` |

Record the mutation and its result in the PR's test plan. If the PR is already open, edit the body it has now (`gh pr view <n> --json body -q .body > <file>`, change that file, `gh pr edit <n> --body-file <file>`); a body written from scratch erases the other sections.

## Don't

- Upload to `temporary-public-storage`. It publishes reports at a public URL. Keep
  reports on disk or in CI artifacts.
- Audit the dev server.
- Install a separate Chrome just for Lighthouse.
