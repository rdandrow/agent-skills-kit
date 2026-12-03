#!/usr/bin/env bash
# Shared helpers for scripts/tests/*.test.sh. Source it; don't run it.
#
# A test file is a list of cases:
#
#   t "<what the case shows>" <expected exit code> '<ERE the output must match>' <command> [args...]
#
# The command's stdout and stderr are captured together. A case passes only when the
# exit code matches AND the output matches the pattern, so a case can't pass because
# the script failed for some other reason. Use '' when the output doesn't matter, and
# `tn` for "the output must NOT match". The command may be a shell function, which is
# how a case feeds stdin or sets up files first.
#
# Every file gets a fresh scratch directory in $T (removed on exit) and $KIT, the
# repo whose scripts are under test: the checkout this file is in, unless KIT_ROOT
# names another one. To prove cases can fail, use scripts/tests/prove.sh, which runs
# the tests inside a broken copy (so KIT is that copy without KIT_ROOT).
# shellcheck shell=bash

# Keep the user's git setup and any calling hook's environment out of the cases: a
# test started from the pre-push hook must not inherit the repo that hook runs in.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=tester@example.invalid
export GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=tester@example.invalid

# shellcheck disable=SC2034  # used by the test files that source this
KIT=${KIT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
# A mistyped KIT_ROOT would fail every case, which looks just like a break being caught.
case "$KIT" in /*) ;; *) echo "  ✘ KIT_ROOT must be an absolute path: $KIT" >&2; exit 2 ;; esac
[ -f "$KIT/scripts/check.sh" ] || { echo "  ✘ KIT_ROOT isn't a checkout of the kit (no scripts/check.sh): $KIT" >&2; exit 2; }
T=$(mktemp -d "${TMPDIR:-/tmp}/kit-tests.XXXXXX") || exit 2
trap 'rm -rf "$T"' EXIT
cases=0 failures=0

_report() { # <ok|FAIL> <name> [<detail>]
	cases=$((cases + 1))
	[ "$1" = ok ] && return 0
	failures=$((failures + 1))
	echo "  ✘ $2"
	printf '%s\n' "$3" | sed 's/^/      /'
}

_case() { # <must match: 1|0> <name> <want rc> <pattern> <command...>
	local must=$1 name=$2 want=$3 pattern=$4 out rc matched=0
	shift 4
	out=$("$@" 2>&1); rc=$?
	if [ -n "$pattern" ] && grep -Eq -- "$pattern" <<<"$out"; then matched=1; fi
	if [ "$rc" != "$want" ]; then
		_report FAIL "$name" "exit $rc, expected $want. Output: ${out:-(none)}"
	elif [ -n "$pattern" ] && [ "$matched" != "$must" ]; then
		if [ "$must" = 1 ]; then
			_report FAIL "$name" "output doesn't match /$pattern/: ${out:-(none)}"
		else
			_report FAIL "$name" "output matches /$pattern/ and must not: $out"
		fi
	else
		_report ok "$name"
	fi
}
t() { _case 1 "$@"; }
tn() { _case 0 "$@"; }

# Call last. Prints this file's totals and sets its exit code.
done_testing() {
	if [ "$failures" -eq 0 ]; then echo "  ✔ $cases cases"; else echo "  ✘ $failures of $cases cases failed"; fi
	[ "$failures" -eq 0 ]
}
