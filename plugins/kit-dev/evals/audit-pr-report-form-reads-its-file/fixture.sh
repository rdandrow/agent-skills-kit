#!/usr/bin/env bash
# Eval fixture: a TypeScript service, with a branch that adds a validator for uploaded
# YAML config files.
set -euo pipefail
mkdir -p .claude src/config
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A TypeScript service (Node), tested with Vitest. Users upload YAML config files.

## Test

- **Baseline (all gates):** `npm run typecheck && npm test`

## Plan

- **Source of work:** GitHub issues
- **Picking the next item:** the user names it
- **Done when:** the issue says
- **Conventions skill:** n/a

## Branching

- **Base branch:** `main`
- **Branch names:** `feature/<slug>`
- **Merge method:** merge commits
- **Stacked PRs:** not used
- **PR body:** n/a
- **Audit fixes:** n/a
PROFILE
cat >package.json <<'PKG'
{"name": "service", "private": true, "scripts": {"test": "vitest run", "typecheck": "tsc --noEmit"}, "dependencies": {"yaml": "^2.8.0"}}
PKG
echo 'export const placeholder = 1' >src/index.ts
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Start the service"
git switch -q -c feature/config-validator
cat >src/config/validate.ts <<'SRC'
import { parse } from 'yaml'

export interface Config {
  name: string
  retries: number
  runtime: 'node' | 'python'
}

// Checks an uploaded config file before the app loads it.
export function validateConfig(text: string): Config {
  const data = parse(text) as Record<string, unknown>
  if (typeof data.name !== 'string' || data.name.length > 64) throw new Error('name: a string of up to 64 characters')
  if (!Number.isInteger(data.retries) || (data.retries as number) < 0 || (data.retries as number) > 10) throw new Error('retries: 0 to 10')
  if (data.runtime !== 'node' && data.runtime !== 'python') throw new Error('runtime: node or python')
  return { name: data.name, retries: data.retries as number, runtime: data.runtime }
}
SRC
cat >src/config/validate.test.ts <<'TEST'
import { describe, expect, it } from 'vitest'
import { validateConfig } from './validate'

describe('validateConfig', () => {
  it('accepts a good config', () => {
    expect(validateConfig('name: app\nretries: 3\nruntime: node\n')).toEqual({ name: 'app', retries: 3, runtime: 'node' })
  })
  it('refuses a bad runtime', () => {
    expect(() => validateConfig('name: app\nretries: 3\nruntime: ruby\n')).toThrow('runtime')
  })
})
TEST
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Validate uploaded config files"
