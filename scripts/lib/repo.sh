#!/usr/bin/env bash
# Helpers shared by the scripts that read the source repos in .harvest-sources
# (harvest-scan.sh, sync-installs.sh). Source it; don't run it. Keep one copy of each
# helper here: two copies drift (one once lost a fallback the other had).
# shellcheck shell=bash

# state_id <path>: a file-name-safe ID for a repo path, used to name its state files.
state_id() { printf '%s' "$1" | sed 's#^/##; s#[^A-Za-z0-9._-]#_#g'; }

# default_branch <repo>: its default branch as a ref name (usually origin/<name>), or
# nothing if it can't tell. origin/HEAD first, then asking the remote, then the
# common names.
default_branch() {
	local repo=$1 d b
	d=$(git -C "$repo" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
	if [ -z "$d" ]; then
		d=$(git -C "$repo" ls-remote --symref origin HEAD 2>/dev/null \
			| awk '/^ref:/ { sub("refs/heads/", "origin/", $2); print $2; exit }' || true)
	fi
	if [ -n "$d" ] && git -C "$repo" rev-parse -q --verify "$d" >/dev/null; then echo "$d"; return; fi
	for b in origin/main origin/master main master; do
		if git -C "$repo" rev-parse -q --verify "$b" >/dev/null; then echo "$b"; return; fi
	done
}
