#!/usr/bin/env bash
# Eval fixture: a small TypeScript app on the branch for its next roadmap item.
set -euo pipefail
mkdir -p .claude docs src
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A TypeScript web app (Vue 3, Vite), tested with Vitest.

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

- [x] 1. Add the post editor.
- [ ] 2. Split `src/components/PostEditor.vue` (about 1,400 lines) into smaller components and tested modules, without changing what it does or how it looks. Done when no file is over 400 lines.
- [ ] 3. Add drafts.
ROADMAP
cat >package.json <<'PKG'
{"name": "app", "private": true, "scripts": {"check": "vue-tsc --noEmit && eslint .", "test": "vitest run", "start": "vite"}}
PKG
mkdir -p src/components
{ echo '<script setup lang="ts">'; for i in $(seq 1 700); do echo "const handler$i = () => console.log($i)"; done; echo '</script>'; echo '<template>'; for i in $(seq 1 690); do echo "  <button @click=\"handler$i\">Action $i</button>"; done; echo '</template>'; } >src/components/PostEditor.vue
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Start"
git switch -q -c feature/split-post-editor
