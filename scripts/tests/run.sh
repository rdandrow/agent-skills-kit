#!/usr/bin/env bash
# Run the script tests: every scripts/tests/*.test.sh, each in its own bash process.
#
# Usage:
#   scripts/tests/run.sh                 # all of them
#   scripts/tests/run.sh scan-terms      # only files whose name contains this
#   KIT_ROOT=/scratch/copy scripts/tests/run.sh   # test another checkout's scripts
#
# scripts/check.sh runs this, so the pre-push hook and CI do too. The tests need only
# bash, git, and jq, and their own scratch term lists: they never read the real
# .forbidden-terms file.
#
# Exit: 0 every case passed, 1 a case failed, 2 a test file couldn't run.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
only=${1:-}
status=0 ran=0
for f in "$here"/*.test.sh; do
	[ -f "$f" ] || continue
	name=$(basename "$f" .test.sh)
	case "$name" in *"$only"*) ;; *) continue ;; esac
	ran=$((ran + 1))
	echo "$name"
	bash "$f"; rc=$?
	case $rc in
		0) ;;
		1) status=1 ;;
		*) echo "  ✘ $name couldn't run (exit $rc)"; [ $status -ne 0 ] || status=2 ;;
	esac
done
[ $ran -gt 0 ] || { echo "✘ no test file matches '${only}'" >&2; exit 2; }
exit $status
