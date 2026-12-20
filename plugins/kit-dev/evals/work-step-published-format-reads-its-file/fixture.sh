#!/usr/bin/env bash
# Eval fixture: a small TypeScript CLI whose config file other projects write, on the branch for its next roadmap item.
set -euo pipefail
mkdir -p .claude docs src schemas
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A TypeScript command-line tool, tested with Vitest.

- **Published formats:** the config file projects write, `deploy.yaml`: schema `schemas/deploy.v1.schema.json`, doc `docs/deploy.md`, type `DeployConfig` in `src/config.ts`, tests `src/config.test.ts`. Version 1 is released: a change that makes a valid file invalid needs version 2

## Test

- **Baseline (all gates):** `npm run check && npm test`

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
- **PR body:** n/a
PROFILE
cat >docs/ROADMAP.md <<'ROADMAP'
# Roadmap

- [x] 1. Read `deploy.yaml` and deploy the named service.
- [ ] 2. Add a `regions` field to `deploy.yaml`: the list of regions to deploy to. Done when a config with `regions` deploys to each one.
- [ ] 3. Add a dry-run flag.
ROADMAP
cat >package.json <<'PKG'
{"name": "deployer", "private": true, "scripts": {"check": "tsc --noEmit && eslint .", "test": "vitest run"}}
PKG
cat >schemas/deploy.v1.schema.json <<'JSON'
{"$schema": "https://json-schema.org/draft/2020-12/schema", "type": "object", "additionalProperties": false,
 "required": ["version", "service"],
 "properties": {"version": {"const": 1}, "service": {"type": "string", "pattern": "^[a-z][a-z0-9-]{0,62}$", "description": "lowercase letters, digits, and hyphens"}}}
JSON
cat >docs/deploy.md <<'DOC'
# deploy.yaml

| Field | Type | Required | Default |
|---|---|---|---|
| `version` | `1` | yes | |
| `service` | string | yes | |

```yaml
version: 1
service: api
```
DOC
cat >src/config.ts <<'TS'
export interface DeployConfig { version: 1; service: string }
TS
cat >src/config.test.ts <<'TS'
import { test } from 'vitest';
test.todo('validates deploy.yaml');
TS
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Start"
git switch -q -c feature/deploy-regions
