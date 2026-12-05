---
name: quality-gates
description: Adopt or tighten a code checker (a linter's rule set, type-aware lint, a type checker's strict mode, PHPStan/Larastan or mypy levels, a formatter) without blocking the repo on old code or weakening the gate. Covers measuring first, proving a new rule bites with a scratch violation, baselines and bulk suppressions that may only shrink, auto-fixes that change behavior, inline suppressions with a reason, raising the level one step per PR, and getting the gate into CI. Use when asked to "add static analysis", "turn on strict mode", "enable type-aware lint", "add PHPStan" or "Larastan", "raise the level", "add a baseline", "suppress these errors", or when a checker's new version or a config change floods the repo with errors.
---

Read **Test** (the **Types / lint / format** line and **Baseline (all gates)**),
**Branching** (**Merge method**, for formatting commits), and **CI** (**Workflows**,
**Required checks**) in `.claude/project-profile.md`. If the profile is missing or those
lines aren't filled in, use `kit-dev:project-profile` (if it's enabled) or ask the
user. Don't guess.

A gate is only worth having if it fails on the problem it's for and can't quietly get
looser. Every step below serves one of those two.

**Which checker, rule set, and level to adopt is the user's decision**, like a budget.
Bring them the numbers from step 1 and a recommendation; don't pick and commit.

Tools change between versions: read the installed version's `--help` and docs before
relying on a flag below. The behaviors quoted here were checked on ESLint 10.15,
typescript-eslint 8.74, TypeScript 6.0, PHPStan 2.4, and mypy 2.4.

## 1. Measure before choosing

Run the candidate config or level over the whole repo **from a separate file or flag**,
leaving the committed config untouched (ESLint `-c <file>`, PHPStan `-c <file>` or
`--level <n>`, mypy `--config-file <file>`; scratch configs in the scratchpad). Never
edit the real config to measure and `git checkout --` it back: that also throws away
other uncommitted edits. Count what it reports, by rule (ESLint `--format json`, PHPStan `--error-format=json`,
mypy's `[code]` suffixes). Report:

- the total, the rules with the most hits, and the files with the most
- which rules found real bugs in a sample you read (open a dozen), and which are style
- the cost of each option: a start level where the count is small enough to fix now,
  against a stricter level with a baseline (step 3)

A rule that's mostly noise here is worth leaving off; say so with the count.

## 2. Prove the new rules bite

Before relying on a gate, show it fails on the problem it's for. Write a scratch file
with the violation the change is meant to catch, **where the checker's project covers
it** (next to real source, not at the repo root), run the checker with the old config
and the new one, and record the count **for the target rule** in each. Then delete the
file. A total can mislead: a type-aware linter reports a file outside its project as a
parsing error, so "0 → 1" can mean the rule never ran. In one repo, a scratch
floating promise (an unawaited `close()`) gave 0 errors under the old lint config and
4 under type-aware rules; that pair of numbers went into the PR.

Also confirm the new config covers every file it should. Type-aware lint fails on files
outside the type checker's project (a tsconfig `include` that misses `test/` or config
files); `kit-dev:add-package` (if it's enabled) covers that for new packages. Plain
`.js`/`.mjs` config files usually need the type-aware rules switched off
(typescript-eslint's `disableTypeChecked` config) rather than added to a tsconfig.

## 3. Existing violations: fix them, or a baseline that only shrinks

Fix them in the same PR when there are few. Otherwise record them in a **baseline**,
so only new code has to pass, and make sure the baseline can only shrink:

| Tool | Baseline | Fails when |
|---|---|---|
| ESLint (bulk suppressions) | `--suppress-all` (or `--suppress-rule <rule>`) writes `eslint-suppressions.json`, counts per file and rule | a file's count for a rule goes up (exit 1); a suppression is left over after its violation is fixed (exit 2) until `--prune-suppressions` removes it |
| PHPStan / Larastan | `--generate-baseline` writes `phpstan-baseline.neon`; include it from the config | a new occurrence of a baselined error appears, or an entry no longer matches ("Ignored error pattern … was not matched in reported errors") |
| mypy | no file: turn `strict` on globally and relax it per module with the flags it can't meet yet (`[mypy-legacy.*]` in `mypy.ini`; `[[tool.mypy.overrides]]` with `module = "legacy.*"` in `pyproject.toml`) | any module not on the list falls short; shrink the list one module at a time |
| TypeScript | none: fix everything, or enable the stricter flags per project (`tsconfig` per package) | |

- **Never pass the opt-out in CI** (`--pass-on-unpruned-suppressions`, PHPStan's
  `reportUnmatchedIgnoredErrors: false`): it turns the ratchet off. Prune locally and
  commit the smaller file.
- **Never regenerate a baseline to absorb new errors.** A baseline diff in a PR should
  only delete lines. One that adds lines loosens the gate: that's the user's call,
  named in the PR, never a side effect of `--generate-baseline` or `--suppress-all`.
- **TypeScript 6 turns `strict` on by default.** A tsconfig without `"strict"` gets
  every strict check after an upgrade from 5.x. Decide on purpose: fix, or set
  `"strict": false` and record it on the profile's **Types / lint / format** line,
  with the condition for turning it back on.

## 4. Auto-fixes change code

`--fix` (and `pint`, `ruff --fix`, a formatter's import plugin) rewrites code, and not
always safely. In one repo, type-aware lint's `--fix` removed a cast as "unnecessary"
that the type checker still needed for an ORM's generic API. After any auto-fix:

1. Run the type checker and the full baseline (`kit-dev:work-step` step 5, if it's
   enabled), not only the linter.
2. Read the diff. Put a needed construct back with an inline suppression and its
   reason (step 5).
3. Commit the auto-fix separately from hand edits, so a reviewer can tell them apart.

Where the new rule exposes a real mismatch, fix the code, not the rule. In the same
repo, test teardowns written `x?.close()` were flagged because the types said `x` was
always set; it isn't when setup fails. A small `release(...resources)` helper typed
`T | undefined` kept the safety and made the types honest.

## 5. Inline suppressions: narrow, with a reason

Each one names the rule, covers one line, and says why:

- ESLint: `// eslint-disable-next-line <rule> -- <reason>`. Make an unused one fail:
  `--report-unused-disable-directives-severity error` (in 10.15 an unused directive
  is only a warning by default), or `linterOptions.reportUnusedDisableDirectives`.
- PHPStan: `// @phpstan-ignore <identifier> (<reason>)`. One that matches nothing
  is an error.
- mypy: `# type: ignore[<code>]  # <reason>`; `--warn-unused-ignores` (part of
  `--strict`) flags stale ones.
- TypeScript: `// @ts-expect-error <reason>`, not `@ts-ignore`: it fails once the
  error is gone.

**Adding a suppression or a baseline entry to get a check green weakens the gate.**
Fix the code. If the fix isn't possible now, ask the user, and put the reason in a
comment beside the suppression or config change and in the PR.
Checkers say the same: PHPStan 2.4 prints, in its own output, that agents must not add
ignore comments or baseline entries to suppress an error.

## 6. Ratchet up, one step per PR

- Raise one level, or turn on one rule group, per PR, with steps 1 to 5 each time. A
  level jump plus its fixes is reviewable; three are not.
- Never lower a level, remove a rule, or widen a baseline in the same PR as other
  work. A loosening is its own change, with its reason, approved by the user.
- When the baseline is empty, delete it and its include, so nothing can grow back
  into it.

## 7. Formatters

A formatter's first run touches most files. Follow `kit-dev:work-step` step 7's rules
for formatting-only changes (if it's enabled): its own commit (its own PR when the
repo squash-merges), listed in `.git-blame-ignore-revs` by the hash that lands on the
base branch, with files that must stay as shipped excluded. Check that the formatter's
plugins don't change behavior: organize-imports plugins remove unused imports and
reorder the rest, so compare each file's imported names before and after.

## 8. Into CI, and record it

1. Make the check-only command a repo script (`--max-warnings 0` or the equivalent
   if warnings should fail), include it in the profile's **Baseline (all gates)**
   command, and have CI run that script (`ci-github-actions`: CI runs the repo's
   scripts, not inline commands). Commit the baseline or suppressions file.
2. If it runs as a new job, its name must become a required check, or a red run
   won't block a merge. That changes repo settings: only with the user's explicit
   approval (`ci-github-actions`, "Required checks").
3. Prove the CI gate can go red (`watch-pr-ci`, "Proving a gate can go red"). It
   pushes a breaking commit: only with the user's go-ahead.
4. Update the profile: the **Types / lint / format** line (the command, the level or
   rule set, the baseline or suppressions file, and that it may only shrink), and
   **CI → Workflows** and **Required checks** if a job changed. Update `CLAUDE.md` if
   it lists the commands.

The PR's test plan records step 1's counts, step 2's before and after, the baseline's
size, and the auto-fix check (step 4).
