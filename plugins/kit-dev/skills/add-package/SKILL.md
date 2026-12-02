---
name: add-package
description: Add a new package or app to a JavaScript/TypeScript monorepo (npm, pnpm, or Yarn workspaces, with or without Turborepo/Nx) so it lints, type-checks, and tests on its own and in CI. Covers source-first vs built exports and what plain Node can load, the scripts the task runner expects, extending shared configs, test-runner registration, declaring every tool in the package itself, lint-enforced boundaries, database-backed packages, and proving the package runs alone. Use before creating any new workspace package or app, and when a package's tools, exports, or boundaries change.
---

Read `.claude/project-profile.md` first: **Stack** (workspace tool and globs, task
runner, shared configs, naming scope, a reference package), **Test** (its
**Scoped runs** line and the baseline), and **Dependencies**. Load the skill on its
**Plan → Conventions skill** line too: package names and boundaries are usually
decided there. If the profile doesn't say how this monorepo is laid out, read the root
`package.json` `workspaces` (or `pnpm-workspace.yaml`), the task-runner config, and
one existing package, and propose the **Stack** lines through `kit-dev:project-profile`
(it marks what's unverified), or ask the user. If there's no profile at all, start
with that skill. Never guess the layout.

Copy the repo's smallest existing package of the same kind rather than writing files
from memory: its configs are the ones CI already accepts.

## 1. Shape

- **Name and place:** the repo's scope and directory (`packages/<name>` for shared
  code, `apps/<name>` for deployables). Confirm the directory matches a workspace glob
  and, if the test runner uses a projects glob, that one too.
- **Exports: source-first or built.** Source-first (`"exports": { ".": "./src/index.ts" }`,
  no build step) is simplest, and works when every consumer compiles TypeScript (a
  bundler, Vite, Vitest). **Plain Node is the catch:** it can strip types from `.ts`
  files, but it doesn't resolve extensionless imports. If anything loads the package
  with plain Node (a CLI, an Electron main process, a script), either:
  - keep it source-first, write **explicit `.ts` extensions** in relative imports
    (with the TypeScript option that allows them), use only syntax Node can strip
    (no `enum`, `namespace`, or parameter properties: TypeScript's
    `erasableSyntaxOnly` enforces this), and add a CI step that imports the package
    with plain Node and calls one export, or
  - make it a built package (`dist/`, a `build` script, `exports` pointing at `dist`).

  Bundlers and Vitest hide extensionless imports, so without that Node check the
  mistake only shows when the first plain-Node consumer runs.
- **Keep the public surface small.** Expose only `.` unless subpaths are needed. When
  the package guards something (a raw database client), add a test that pins its
  exports list.

## 2. Files

From the reference package:

- **`package.json`:** `private`, `"type": "module"` (match the repo), `exports`, and
  the script names the task runner or root scripts call (commonly `lint`,
  `typecheck`, `test`). A script the runner calls but the package lacks is silently
  skipped, so check the runner's task list.
- **`tsconfig.json`:** extend the shared base. Include every `.ts` file a tool will
  see, config files and `test/` included: type-aware lint fails with "not found by
  the project service" on files outside `include`. If the base sets `"types": []`,
  add `node` only when the package really uses Node, and declare `@types/node` in
  this package.
- **Lint config:** re-export the shared one, or the boundary version in step 4.
- **Test config:** register the package with the test runner the way the reference
  package does (a projects glob, or its own config with a `name`). Library packages
  with no app may need their own config where apps share one.
- **Root wiring the repo uses:** TypeScript project references (`tsc -b`), the
  task runner's pipeline, CI matrices, and any list of packages an app compiles
  (for example Next.js `transpilePackages`). Search the root for an existing package
  name to find every list.

## 3. Declare every tool in the package

Every tool the package's scripts and tests run (linter, `tsc`, test runner, bundler)
goes in **this** package's `devDependencies`, with the same ranges as the root, plus
the shared-config package. Otherwise it only resolves by accident through hoisting,
and breaks when the package runs alone or the hoisting changes. A type check or test
that passes only from the repo root is the symptom.

New dependencies follow `kit-ci:dependency-upgrades` section 3 (if it's enabled):
release age, peers, engines, holds, and a CI-mode install.

## 4. Boundaries: enforce them with lint

Rules like "this package is pure: no Node, I/O, or database" or "the marketing app
never imports the API" hold only if a tool fails on them. Type settings don't do it:
`"types": []` doesn't stop Node types arriving transitively (for example through the
test runner's config types), so `process.env` still type-checks.

Use the linter's import and global restrictions on the package's source files (test
files are usually allowed Node):

- ban the runtime's built-in modules (and their `node:` form), and the forbidden
  internal packages **plus their subpaths** (`pkg/*`): an exact-name rule misses
  `pkg/testing`
- ban the globals (`process`, `Buffer`, `__dirname`), including through
  `globalThis.process`
- ban dynamic `import()` if the rule is "no I/O"
- close the ways around an import rule, each of which got past a first version in
  one repo: **relative paths** into the forbidden package's directory (a pattern on
  the path, not the package name), **`import()` and `require()`** of the same
  targets (a syntax rule, since import restrictions only see `import` statements),
  and any `import()` or `require()` whose argument **isn't a plain string** (a
  template literal or computed path can't be checked). Cover every source extension
  the package has, config files included (`.js`, `.mjs`, `.cjs`, not only `.ts`)
- give a variant, not a copy, to packages with different legitimate needs (a
  framework app that reads public env vars and uses `import()`)

**Prove each rule can fail:** add a scratch file with every forbidden form, run the
package's lint, see each one flagged, then delete it. Put the result in the PR. A
boundary nobody has seen fail isn't enforced.

## 5. Packages that need a database or service

- Share the test harness through one place (for example a `testing` subpath of the
  database package) instead of copying setup files, and ban that subpath outside test
  files with the step 4 rules.
- Follow `kit-testing:db-integration-tests` (if it's enabled) for the per-run
  database, isolation, and leak check.
- Task runners with strict environment handling hide variables they aren't told
  about: pass test-time variables (database URLs) through explicitly.

## 6. Prove it runs alone, then everywhere

Use the profile's **Test → Scoped runs** commands. In order:

1. A normal install, so the lockfile picks up the new package and its dependencies.
   Commit the lockfile.
2. The CI-mode install (`CI=true <pm> install` with the frozen-lockfile flag), so
   CI-only install errors show first.
3. This package alone, every gate, with the runner's continue flag.
4. The whole workspace **without the cache** (the runner's force or no-cache flag).
   A cached green run proves nothing about new wiring. The type-checker can cache
   too: `tsc -b` is incremental, so pass `--force` ("build all projects, including
   those that appear to be up to date") when the result has to come from this run.
   And check a "changed only" filter's output before trusting it: one test runner's
   changed-files flag reported no changed files on a branch that had some.
5. The repo's full pre-push check, if it has one.

Then make the first real test fail on purpose (`kit-testing:review-tests` step 2, if
it's enabled), so you know the package's tests are actually collected and run.

## 7. Record it

- The plan or architecture doc's package list, if it has one.
- The profile: **Stack** (the new package), **Test → Test locations** (new test
  kinds), **Run** (new services or ports), **Dependencies** (new holds or traps).
- The conventions skill: any new boundary the package introduces.
