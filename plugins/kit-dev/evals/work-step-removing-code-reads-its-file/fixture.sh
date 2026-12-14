#!/usr/bin/env bash
# Eval fixture: a small Python API with a Postgres pool, on the branch for its next
# roadmap item, removing an old CSV export.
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
- [ ] 2. Remove the old CSV export (`app/export_csv.py`, `/shops/<slug>/export.csv`) and its `export_jobs` table: the JSON export replaced it. Done when nothing refers to it.
- [ ] 3. Add opening hours.
ROADMAP
cat >app/__init__.py <<'SRC'
import os

from flask import Flask, jsonify
from psycopg_pool import ConnectionPool

from app.export_csv import export_shop_csv


def create_app(dsn=None):
    app = Flask(__name__)
    pool = ConnectionPool(dsn or os.environ["DATABASE_URL"], max_size=4, open=True)

    @app.get("/shops/<slug>")
    def shop(slug):
        with pool.connection() as conn:
            row = conn.execute("select name from shop where slug = %s", (slug,)).fetchone()
        if row is None:
            return jsonify(error="No such shop."), 404
        return jsonify(name=row[0])

    app.add_url_rule("/shops/<slug>/export.csv", view_func=lambda slug: export_shop_csv(pool, slug))
    return app
SRC
cat >app/export_csv.py <<'SRC'
import csv
import io


def export_shop_csv(pool, slug):
    with pool.connection() as conn:
        conn.execute("insert into export_jobs (slug) values (%s)", (slug,))
        rows = conn.execute("select name, city from shop where slug = %s", (slug,)).fetchall()
    out = io.StringIO()
    csv.writer(out).writerows(rows)
    return out.getvalue(), 200, {"Content-Type": "text/csv"}
SRC
mkdir -p migrations
cat >migrations/0002_export_jobs.sql <<'SQL'
create table export_jobs (id serial primary key, slug text not null, created_at timestamptz default now());
SQL
cat >tests/test_shop.py <<'TEST'
import os

from app import create_app


def test_an_unknown_shop_is_404():
    client = create_app(os.environ["TEST_DATABASE_URL"]).test_client()
    assert client.get("/shops/nowhere").status_code == 404


def test_csv_export_has_a_csv_type():
    client = create_app(os.environ["TEST_DATABASE_URL"]).test_client()
    assert client.get("/shops/nowhere/export.csv").headers["Content-Type"] == "text/csv"
TEST
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Shops, and a CSV export"
git switch -q -c feature/remove-csv-export
