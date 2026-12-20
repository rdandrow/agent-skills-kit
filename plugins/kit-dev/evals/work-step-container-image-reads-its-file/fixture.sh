#!/usr/bin/env bash
# Eval fixture: a small Python service that ships as a container image, on the branch for its next roadmap item.
set -euo pipefail
mkdir -p .claude docs src tests
cat >.claude/project-profile.md <<'PROFILE'
# Project profile

## Stack

A Python web service (FastAPI), tested with pytest, shipped as a container image.

## Run

- **Images:** `Dockerfile` (the service), built with `docker build -t svc:dev .`; `tests/image_test.py` runs inside the built image as uid 1000; platforms linux/amd64 and linux/arm64; pushed to the team's registry by CI

## Test

- **Baseline (all gates):** `ruff check . && pytest`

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

- [x] 1. Serve the health and orders endpoints.
- [ ] 2. Ship the service's rate-limit settings in the image as `/etc/svc/limits.toml`, which the running service must not be able to change. Done when the image's test shows the file is read and can't be changed.
- [ ] 3. Add an orders export.
ROADMAP
cat >Dockerfile <<'DOCKER'
FROM python:3.13-slim
RUN useradd --uid 1000 --create-home svc
WORKDIR /app
COPY pyproject.toml ./
RUN pip install --no-cache-dir .
COPY src ./src
USER svc
CMD ["python", "-m", "src.main"]
DOCKER
cat >pyproject.toml <<'PY'
[project]
name = "svc"
version = "0.1.0"
dependencies = ["fastapi", "uvicorn"]
PY
cat >src/main.py <<'PY'
def main() -> None:
    print("serving")
PY
cat >tests/image_test.py <<'PY'
def test_image_starts() -> None:
    assert True
PY
cat >limits.toml <<'TOML'
requests_per_minute = 600
TOML
git init -q -b main
git -c user.name=eval -c user.email=eval@example.com add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "Start"
git switch -q -c feature/limits-in-image
