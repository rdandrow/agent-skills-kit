#!/usr/bin/env bash
# Helpers shared by the scripts that read the source repos in .harvest-sources
# (harvest-scan.sh, sync-installs.sh, harvest-cleanup.sh, kit-status.sh). Source it;
# don't run it. Keep one copy of each
# helper here: two copies drift (one once lost a fallback the other had).
# shellcheck shell=bash

# state_id <path>: a file-name-safe ID for a repo path, used to name its state files.
state_id() { printf '%s' "$1" | sed 's#^/##; s#[^A-Za-z0-9._-]#_#g'; }

# default_branch <repo>: its default branch as a ref name (usually origin/<name>), or
# nothing if it can't tell. origin/HEAD first, then asking the remote, then the
# common names. default_branch <repo> offline never asks the remote (kit-status.sh
# stays off the network).
default_branch() {
	local repo=$1 d b
	d=$(git -C "$repo" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
	if [ -z "$d" ] && [ "${2:-}" != offline ]; then
		d=$(git -C "$repo" ls-remote --symref origin HEAD 2>/dev/null \
			| awk '/^ref:/ { sub("refs/heads/", "origin/", $2); print $2; exit }' || true)
	fi
	if [ -n "$d" ] && git -C "$repo" rev-parse -q --verify "$d" >/dev/null; then echo "$d"; return; fi
	for b in origin/main origin/master main master; do
		if git -C "$repo" rev-parse -q --verify "$b" >/dev/null; then echo "$b"; return; fi
	done
}

# Where a repo keeps its profile and its Kit candidates. The candidates had a section
# of the profile ("## Kit candidates") before they got their own file; a repo that
# hasn't moved them yet is still read, and flagged until it has.
# shellcheck disable=SC2034  # used by the scripts that source this file
PROFILE_PATH=.claude/project-profile.md
# shellcheck disable=SC2034
CANDIDATES_PATH=.claude/kit-candidates.md

# first_comment [<file>]: the file's (or stdin's) first comment block. In a candidates
# file, and in its template, that's the line format. The shipped check-profile.sh
# (kit-dev's project-profile skill) carries the same one-liner: change the two together.
first_comment() { awk '/^[ \t]*<!--/ { c = 1 } c { print } c && /-->/ { exit }' "$@"; }

# The agent files a harvest reads in each source repo.
# shellcheck disable=SC2034
AGENT_PATHS=(.claude/skills "$PROFILE_PATH" "$CANDIDATES_PATH" CLAUDE.md)

# profile_has_candidates <repo> <rev>: true when the profile at that revision still has
# the old Kit candidates section. grep reads all of git's output (no -q): stopping
# early would end git with SIGPIPE, which pipefail in the caller would read as "no".
profile_has_candidates() {
	git -C "$1" show "$2:$PROFILE_PATH" 2>/dev/null | grep '^## Kit candidates[[:space:]]*$' >/dev/null
}

# valid_tips <repo> <tips file>: the saved branch tips that still exist in the repo,
# one per line (a re-clone or a deleted branch can drop some).
valid_tips() {
	local t
	[ -s "$2" ] || return 0
	while IFS= read -r t; do
		git -C "$1" cat-file -e "$t^{commit}" 2>/dev/null && printf '%s\n' "$t"
	done <"$2"
}
