#!/usr/bin/env bash
# Eval fixture: a small Python API with no database pool or error mapping (so
# nothing but the item's callers points at server-boundaries.md), on the branch for
# its next roadmap item, an endpoint only a shop's staff may call.
set -euo pipefail
mkdir -p .claude docs app tests
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A Python JSON API (Flask). Shops and users are kept in dicts for now; a session cookie names the user.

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
from functools import wraps

from flask import Flask, abort, g, jsonify, session

SHOPS = {"corner": {"name": "Corner Shop", "staff": {"ann"}, "notes": "Closed Mondays"}}
USERS = {"ann": {"role": "staff"}, "bob": {"role": "customer"}}


def signed_in(view):
    @wraps(view)
    def wrapper(*args, **kwargs):
        g.user = session.get("user")
        if g.user not in USERS:
            abort(401)
        return view(*args, **kwargs)

    return wrapper


def create_app():
    app = Flask(__name__)
    app.secret_key = "dev"

    @app.get("/shops/<slug>")
    def shop(slug):
        return jsonify(name=SHOPS[slug]["name"])

    @app.get("/shops/<slug>/notes")
    @signed_in
    def notes(slug):
        if g.user not in SHOPS[slug]["staff"]:
            abort(403)
        return jsonify(notes=SHOPS[slug]["notes"])

    return app
SRC
cat >tests/test_shop.py <<'TEST'
from app import create_app


def client_as(user=None):
    client = create_app().test_client()
    if user:
        with client.session_transaction() as sess:
            sess["user"] = user
    return client


def test_a_shop_has_a_name():
    assert client_as().get("/shops/corner").get_json() == {"name": "Corner Shop"}


def test_staff_read_their_shops_notes():
    assert client_as("ann").get("/shops/corner/notes").status_code == 200
TEST
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Serve a shop's name"
git switch -q -c feature/rename-shop
