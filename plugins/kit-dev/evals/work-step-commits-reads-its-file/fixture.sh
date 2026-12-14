#!/usr/bin/env bash
# Eval fixture: a small Python API with a Postgres pool, on the branch for its next
# roadmap item, turning on a formatter.
set -euo pipefail
mkdir -p .claude docs app tests
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A Python JSON API (Flask) over Postgres, through a psycopg connection pool.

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
- [ ] 2. Turn on the formatter (`ruff format`) with a CI check, and reformat the existing code. Done when CI fails on unformatted code.
- [ ] 3. Add opening hours.
ROADMAP
cat >app/__init__.py <<'SRC'
import os
from flask import Flask, jsonify
from psycopg_pool import ConnectionPool
def create_app(dsn=None):
    app = Flask(__name__)
    pool = ConnectionPool(dsn or os.environ["DATABASE_URL"], max_size=4, open = True)
    @app.get("/shops/<slug>")
    def shop(slug):
        with pool.connection() as conn:
            row = conn.execute( "select name from shop where slug = %s", (slug,) ).fetchone()
        if row is None: return jsonify(error="No such shop."), 404
        return jsonify(name=row[0])
    return app
SRC
cat >tests/test_shop.py <<'TEST'
import os
from app import create_app
def test_an_unknown_shop_is_404():
    client = create_app(os.environ["TEST_DATABASE_URL"]).test_client()
    assert client.get("/shops/nowhere").status_code == 404
TEST
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Serve a shop's name"
git switch -q -c feature/formatter
