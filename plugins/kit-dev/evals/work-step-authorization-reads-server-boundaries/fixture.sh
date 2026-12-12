#!/usr/bin/env bash
# Eval fixture: a small Python API with no database pool or error mapping (so
# nothing but the item's callers points at server-boundaries.md), on the branch for
# its next roadmap item, an endpoint only a shop's staff may call.
set -euo pipefail
mkdir -p .claude docs app tests
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A Python JSON API (Flask). Shops are kept in a dict for now.

## Test

- **Baseline (all gates):** `pytest -q`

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

- [x] 1. Serve one shop's name at `/shops/<slug>`.
- [ ] 2. Let a shop's staff rename it: `PATCH /shops/<slug>`. Customers and other shops' staff can't.
- [ ] 3. Add opening hours.
ROADMAP
cat >app/__init__.py <<'SRC'
from flask import Flask, jsonify

SHOPS = {"corner": {"name": "Corner Shop", "staff": {"ann"}}}


def create_app():
    app = Flask(__name__)

    @app.get("/shops/<slug>")
    def shop(slug):
        return jsonify(name=SHOPS[slug]["name"])

    return app
SRC
cat >tests/test_shop.py <<'TEST'
from app import create_app


def test_a_shop_has_a_name():
    client = create_app().test_client()
    assert client.get("/shops/corner").get_json() == {"name": "Corner Shop"}
TEST
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Serve a shop's name"
git switch -q -c feature/rename-shop
