#!/usr/bin/env bash
# Prove that script tests can fail: break the scripts in a throwaway copy of this repo,
# one mutation at a time, and run their tests against each break.
#
# Usage: scripts/tests/prove.sh <spec-file> [--keep]
#
# The spec is mutate.sh's (plugins/kit-testing/skills/review-tests/mutate.sh): one
# mutation per line, four TAB-separated fields (and an optional fifth, the match
# number, for one of several identical matches), with paths relative to the repo root:
#   scripts/harvest-scan.sh <TAB> <exact old text> <TAB> <new text> <TAB> scripts/tests/run.sh harvest-scan
# The test command may name only the cases about the rule the break touches, which is
# what keeps a round over a long test file short (a pattern no case matches exits 2,
# so it fails the unbroken run):
#   … <TAB> scripts/tests/run.sh check --case '*budget*'
# A path that is absolute or contains ".." is refused: it could reach the real checkout.
#
# The copy holds every file git would publish (tracked, plus new files not ignored), so
# uncommitted work is included and the gitignored local files are not. It's a git repo
# of its own, with one commit, made without the user's git config or hooks. mutate.sh
# then checks each old text occurs exactly once (or at least N times, given a match
# number N), runs each test command once unbroken (it must pass), applies, runs, and
# restores each mutation in the copy, and runs each command once more at the end.
#
# mutate.sh's backups, logs, and summary.tsv go to a separate directory, outside the
# copy (so they can't become files the tests scan), and are kept: the table's Log
# column points at them. Delete that directory when you're done.
#
# A break the tests catch is "killed". "SURVIVED" means no case noticed it: add one.
# "killed?" means its log shows the code didn't parse or load, so the tests may never
# have run: rewrite that break. "timed out" means the tests hung until mutate.sh's time
# limit (MUTATE_TIMEOUT, or ten times the unbroken run and at least 60 s): read its log,
# and add a case that fails outright. An old text that isn't found stops the run before
# anything changes, so a break can't silently do nothing (which a sed loop allows).
#
# --keep also leaves the copy in place and prints its path.
# Exit: mutate.sh's: 0 none survived, 1 something survived, 2 no break was left applied
# (a bad spec, a test that fails unbroken, no working perl or a bad MUTATE_TIMEOUT for
# mutate.sh's time limit); or a test command that rewrote a spec'd file, which stays
# rewritten; 3 a restore failed, a test fails or is stopped by the limit after the last
# restore, or the time limit's wrapper failed; 130 stopped by Ctrl-C, TERM, or HUP. Exit 0
# can still hold a "timed out" or "killed?" row, which a test plan doesn't count as
# proved (kit-script-review section 5): read the table.
set -uo pipefail

usage() { echo "usage: prove.sh <spec-file> [--keep]" >&2; exit 2; }
keep=0 spec=""
for arg in "$@"; do
	case "$arg" in
		--keep) keep=1 ;;
		-*) usage ;;
		*) [ -z "$spec" ] || usage; spec=$arg ;;
	esac
done
[ -n "$spec" ] || usage
[ -f "$spec" ] || { echo "✘ prove: no spec file $spec" >&2; exit 2; }
spec=$(cd "$(dirname "$spec")" && pwd)/$(basename "$spec")

# Every mutated file must be a relative path inside the copy.
bad=0 n=0
while IFS= read -r line || [ -n "$line" ]; do
	n=$((n + 1))
	case "$line" in '' | '#'*) continue ;; esac
	f=${line%%$'\t'*}
	case "$f" in
		/* | ..* | */..* | *../*) echo "✘ prove: line $n: '$f' must be a path inside the repo, relative to its root" >&2; bad=1 ;;
	esac
done <"$spec"
[ $bad -eq 0 ] || exit 2

# The tests must run against the copy: an inherited KIT_ROOT would point them elsewhere.
unset KIT_ROOT
root=$(cd "$(dirname "$0")/../.." && pwd)
mutate=$root/plugins/kit-testing/skills/review-tests/mutate.sh
[ -x "$mutate" ] || { echo "✘ prove: can't find $mutate" >&2; exit 2; }

copy=$(mktemp -d "${TMPDIR:-/tmp}/kit-prove.XXXXXX") || exit 2
work=$(mktemp -d "${TMPDIR:-/tmp}/kit-prove-logs.XXXXXX") || exit 2
[ $keep -eq 1 ] || trap 'rm -rf "$copy"' EXIT
# The reading tar stops at the end-of-archive mark; `cat` takes the padding the writing
# one still sends, which otherwise dies of a closed pipe now and then (seen on a macOS
# runner: "tar: Write error", with the copy complete).
(cd "$root" && git ls-files -co --exclude-standard -z | tar --null -T - -cf -) | (tar -xf - -C "$copy"; rc=$?; cat >/dev/null; exit $rc) \
	|| { echo "✘ prove: couldn't copy the repo" >&2; exit 2; }
echo "Copy: $copy$([ $keep -eq 1 ] && echo ' (kept)')" >&2

cd "$copy" || exit 2
# A git repo of its own (one commit), so tests that ask git about the repo, or run
# prove.sh again inside it, work there too. Without the user's config, hooks, or an
# inherited GIT_DIR: a signing prompt or a commit hook must not stop it.
{
	env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
		git init -q &&
	env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
		git add -A &&
	env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
		git -c user.name=prove -c user.email=prove@example.invalid -c core.hooksPath=/dev/null \
		commit -qm copy
} >/dev/null 2>&1 || { echo "✘ prove: couldn't make the copy a git repo" >&2; exit 2; }
"$mutate" "$spec" "$work"
