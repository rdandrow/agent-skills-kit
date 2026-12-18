#!/usr/bin/env bash
# Run the script tests: every scripts/tests/*.test.sh, each in its own bash process.
#
# Usage:
#   scripts/tests/run.sh                 # all of them
#   scripts/tests/run.sh scan-terms      # the file of that name; when there is none,
#                                        # every file whose name contains this
#   scripts/tests/run.sh check --case '*budget*'   # only the cases whose names match
#   KIT_ROOT=/scratch/copy scripts/tests/run.sh   # test another checkout's scripts
#
# --case '<glob>' (after the file name, or alone for every file) runs only the cases
# whose whole name matches the shell pattern, so put a * on each side of a word. It is
# for a prove.sh round: a break then runs the cases about the rule it breaks, not the
# whole file. A file with no matching case says so and counts as nothing; when no file
# has one, the run exits 2, so a mistyped pattern can't pass with nothing run. Cases
# the filter skips don't run their commands: one that relies on what an earlier case
# left behind can fail under a filter (widen the pattern to take both in).
#
# scripts/check.sh runs this, so the pre-push hook and CI do too (and CI's macOS job
# runs it directly). The tests need bash, git, and jq; under CI, ShellCheck and
# actionlint too (python3 for check-installs, sync-installs, and harvest-cleanup, whose
# cases are skipped locally without it, as is mutate's terminal case), and their own scratch term lists: they never read the real
# .forbidden-terms file.
#
# Exit: 0 every case passed, 1 a case failed, 2 a test file couldn't run, or no case
# matched --case.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
only="" filter="" have_filter=0
while [ $# -gt 0 ]; do
	case "$1" in
		--case)
			[ $# -ge 2 ] && [ -n "$2" ] || { echo "✘ run.sh: --case needs a pattern, such as --case '*budget*'" >&2; exit 2; }
			filter=$2; have_filter=1; shift 2 ;;
		-*) echo "usage: run.sh [<a test file's name, or part of one>] [--case '<glob>']" >&2; exit 2 ;;
		*) [ -z "$only" ] || { echo "usage: run.sh [<a test file's name, or part of one>] [--case '<glob>']" >&2; exit 2; }
			only=$1; shift ;;
	esac
done
# lib.sh reads the filter from here. One left in the environment would thin every run
# without a word, so only the flag sets it.
unset KIT_TEST_CASE
[ "$have_filter" -eq 0 ] || export KIT_TEST_CASE=$filter
status=0 ran=0 matched=0 broken=0
# The files are independent (each has its own scratch directory), so they run side by
# side; their output is held and printed in name order.
out=$(mktemp -d "${TMPDIR:-/tmp}/kit-tests-out.XXXXXX") || exit 2
trap 'rm -rf "$out"' EXIT
names=()
# A file named exactly that is the one meant: "check" is check.test.sh, not also
# check-installs and check-profile, which a part of a name would take.
exact=0
for f in "$here"/*.test.sh; do
	name=$(basename "$f" .test.sh)
	[ "$name" = "$only" ] && exact=1
done
for f in "$here"/*.test.sh; do
	[ -f "$f" ] || continue
	name=$(basename "$f" .test.sh)
	if [ "$exact" -eq 1 ]; then
		[ "$name" = "$only" ] || continue
	else
		case "$name" in *"$only"*) ;; *) continue ;; esac
	fi
	names+=("$name")
	( bash "$f" >"$out/$name.log" 2>&1; echo $? >"$out/$name.rc" ) &
done
wait
for name in ${names[@]+"${names[@]}"}; do
	ran=$((ran + 1))
	echo "$name"
	cat "$out/$name.log"
	rc=$(cat "$out/$name.rc" 2>/dev/null || echo 2)
	# With --case: a file that ran at least one case prints its totals. One that
	# matched nothing, skipped itself (a missing tool), or couldn't run doesn't count.
	if [ "$have_filter" -eq 1 ] && grep -Eq '^  (✔ [0-9]+ cases|✘ [0-9]+ of [0-9]+ cases failed)' "$out/$name.log"; then matched=$((matched + 1)); fi
	case $rc in
		0) ;;
		1) status=1 ;;
		*) echo "  ✘ $name couldn't run (exit $rc)"; broken=1; [ $status -ne 0 ] || status=2 ;;
	esac
done
[ $ran -gt 0 ] || { echo "✘ no test file matches '${only}'" >&2; exit 2; }
if [ "$have_filter" -eq 1 ] && [ "$matched" -eq 0 ]; then
	if [ "$broken" -eq 1 ]; then
		# The pattern may be right: the file stopped before it reached a case.
		echo "✘ no case ran under --case '$filter': a file couldn't run (above), so nothing was tested" >&2
	else
		echo "✘ no case matches --case '$filter' in the $ran file(s) run: nothing was tested" >&2
	fi
	exit 2
fi
exit $status
