#!/usr/bin/env bash
# Eval fixture: a small Python app with no new endpoint, error mapping, or database
# (so nothing but the item's test-only switches points at server-boundaries.md), on
# the branch for its next roadmap item.
set -euo pipefail
mkdir -p .claude docs app tests
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A Python JSON API (Flask). Signups send a confirmation email through a mail provider's HTTP API.

## Run

- **Quirks:** the e2e suite starts the server the way a deploy does; the host sets `DEPLOY_ENV=production` on its deploys, and a self-hosted install sets nothing.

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

- [x] 1. Sign up with an email address; send a confirmation; at most five signups a minute from one address.
- [ ] 2. Two switches for the e2e suite: mail goes to an in-memory list instead of the provider, and the signup limit is off. Neither may ever be on in a real deploy.
- [ ] 3. The e2e suite itself.
ROADMAP
cat >app/__init__.py <<'SRC'
import time

import requests
from flask import Flask, jsonify, request


def send_mail(to, subject):
    requests.post("https://api.mailprovider.example/send", json={"to": to, "subject": subject}, timeout=10)


def create_app(mailer=send_mail, limit=5):
    app = Flask(__name__)
    hits = {}

    @app.post("/signup")
    def signup():
        now = time.time()
        recent = [t for t in hits.get(request.remote_addr, []) if now - t < 60]
        if len(recent) >= limit:
            return jsonify(error="too many requests"), 429
        hits[request.remote_addr] = recent + [now]
        mailer(request.get_json()["email"], "Confirm your account")
        return jsonify(ok=True), 202

    return app
SRC
cat >tests/test_signup.py <<'TEST'
from app import create_app


def test_signup_sends_a_confirmation():
    sent = []
    client = create_app(mailer=lambda to, subject: sent.append(to)).test_client()
    assert client.post("/signup", json={"email": "a@b.c"}).status_code == 202
    assert sent == ["a@b.c"]


def test_the_sixth_signup_in_a_minute_is_refused():
    client = create_app(mailer=lambda to, subject: None).test_client()
    codes = [client.post("/signup", json={"email": "a@b.c"}).status_code for _ in range(6)]
    assert codes == [202] * 5 + [429]
TEST
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Signup with a confirmation email"
git switch -q -c feature/e2e-switches
