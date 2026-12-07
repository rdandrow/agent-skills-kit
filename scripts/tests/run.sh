#!/usr/bin/env bash
# Run the script tests: every scripts/tests/*.test.sh, each in its own bash process.
#
# Usage:
#   scripts/tests/run.sh                 # all of them
#   scripts/tests/run.sh scan-terms      # only files whose name contains this
#   KIT_ROOT=/scratch/copy scripts/tests/run.sh   # test another checkout's scripts
#
# scripts/check.sh runs this, so the pre-push hook and CI do too (and CI's macOS job
# runs it directly). The tests need bash, git, and jq; under CI, ShellCheck and
# actionlint too (python3 for check-installs, sync-installs, and harvest-cleanup, whose
# cases are skipped locally without it), and their own scratch term lists: they never read the real
# .forbidden-terms file.
#
# Exit: 0 every case passed, 1 a case failed, 2 a test file couldn't run.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
only=${1:-}
status=0 ran=0
# The files are independent (each has its own scratch directory), so they run side by
# side; their output is held and printed in name order.
out=$(mktemp -d "${TMPDIR:-/tmp}/kit-tests-out.XXXXXX") || exit 2
trap 'rm -rf "$out"' EXIT
names=()
for f in "$here"/*.test.sh; do
	[ -f "$f" ] || continue
	name=$(basename "$f" .test.sh)
	case "$name" in *"$only"*) ;; *) continue ;; esac
	names+=("$name")
	( bash "$f" >"$out/$name.log" 2>&1; echo $? >"$out/$name.rc" ) &
done
wait
for name in ${names[@]+"${names[@]}"}; do
	ran=$((ran + 1))
	echo "$name"
	cat "$out/$name.log"
	rc=$(cat "$out/$name.rc" 2>/dev/null || echo 2)
	case $rc in
		0) ;;
		1) status=1 ;;
		*) echo "  ✘ $name couldn't run (exit $rc)"; [ $status -ne 0 ] || status=2 ;;
	esac
done
[ $ran -gt 0 ] || { echo "✘ no test file matches '${only}'" >&2; exit 2; }
exit $status
