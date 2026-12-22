# Changelog: kit-agents

What changed in each version for a repo that uses this plugin, newest first, and what
that repo has to do, if anything. A version is released when it reaches `main` (the date is its tag's, in UTC); its
tag is `kit-agents--v<version>`. Versions before 0.1.3 are in the tags and the git history.

## 1.0.0 (2026-12-22)

The first stable version. Nothing changed since 0.1.9 and nothing breaks: the number
now promises what the kit's README says under **Compatibility**. Within 1.x, the
names of this plugin's skills and agents, the profile headings and lines they read,
and its shipped scripts' flags, exit codes, and output stay as they are.

Nothing to do.

## 0.1.9 (2026-12-20)

- `codebase-auditor` and `coverage-assessor` say first when Glob or Grep failed: an
  answer about every file is then a sample, and a test not found looks like a gap.
  `delegate` pastes the file list into a brief about every file.
- `coverage-assessor` suggests mutations of rules kept in data files (a schema, a
  config limit) as well as app code. Nothing to do.

## 0.1.8 (2026-12-14)

- `delegate`: an audit of a PR or branch another session wrote, and its fixes,
  follow `kit-dev:audit-pr` (new in kit-dev 1.11.0). Nothing to do.

## 0.1.7 (2026-12-08)

- `delegate`: a claim about how a platform (a browser, a runtime, a parser) treats
  an input is probed before a fix is written around it, even when the plan or an
  earlier review states it too. Nothing to do.

## 0.1.6 (2026-12-07)

- A new eval case for `delegate`: a delegated audit must call `kit-agents:codebase-auditor` by its full name. Nothing to do.

## 0.1.5 (2026-12-07)

- Added this changelog. Nothing to do.

## 0.1.4 (2026-12-07)

- A shorter description for `delegate`, with the same trigger phrases. Nothing to do.

## 0.1.3 (2026-12-06)

- `delegate` records a lesson about a sub-agent in `.claude/kit-candidates.md` (through `kit-dev:wrap-up`), where Kit candidates live since `kit-dev` 1.0.0. Nothing to do beyond that plugin's own move.
