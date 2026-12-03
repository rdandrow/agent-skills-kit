#!/usr/bin/env bash
# Prove that script tests can fail: break the scripts in a throwaway copy of this repo,
# one mutation at a time, and run their tests against each break.
#
# Usage: scripts/tests/prove.sh <spec-file> [--keep]
#
# The spec is mutate.sh's (plugins/kit-testing/skills/review-tests/mutate.sh): one
# mutation per line, four TAB-separated fields, with paths relative to the repo root:
#   scripts/harvest-scan.sh <TAB> <exact old text> <TAB> <new text> <TAB> scripts/tests/run.sh harvest-scan
# The copy holds every file git would publish (tracked, plus new files not ignored), so
# uncommitted work is included and the gitignored local files are not. It's a git repo
# of its own, with one commit. mutate.sh then
# checks each old text occurs exactly once, runs each test command once unbroken (it
# must pass), and applies, runs, and restores each mutation in the copy.
#
# A break the tests catch is "killed". "SURVIVED" means no case noticed it: add one. An
# old text that isn't found stops the run before anything changes, so a mutation can't
# silently do nothing (which a sed loop would allow).
#
# --keep leaves the copy in place and prints its path. Without it, the copy is removed.
# Exit: mutate.sh's: 0 every break caught, 1 something survived, 2 a bad spec or a test
# that fails unbroken, 3 a restore failed.
set -uo pipefail

keep=0 spec=""
for arg in "$@"; do
	case "$arg" in
		--keep) keep=1 ;;
		-*) echo "usage: prove.sh <spec-file> [--keep]" >&2; exit 2 ;;
		*) [ -z "$spec" ] || { echo "usage: prove.sh <spec-file> [--keep]" >&2; exit 2; }; spec=$arg ;;
	esac
done
[ -n "$spec" ] || { echo "usage: prove.sh <spec-file> [--keep]" >&2; exit 2; }
[ -f "$spec" ] || { echo "✘ prove: no spec file $spec" >&2; exit 2; }
spec=$(cd "$(dirname "$spec")" && pwd)/$(basename "$spec")

root=$(cd "$(dirname "$0")/../.." && pwd)
mutate=$root/plugins/kit-testing/skills/review-tests/mutate.sh
[ -x "$mutate" ] || { echo "✘ prove: can't find $mutate" >&2; exit 2; }

copy=$(mktemp -d "${TMPDIR:-/tmp}/kit-prove.XXXXXX") || exit 2
[ $keep -eq 1 ] || trap 'rm -rf "$copy"' EXIT
(cd "$root" && git ls-files -co --exclude-standard -z | tar --null -T - -cf -) | tar -xf - -C "$copy" \
	|| { echo "✘ prove: couldn't copy the repo" >&2; exit 2; }
echo "Copy: $copy$([ $keep -eq 1 ] && echo ' (kept)')" >&2

cd "$copy" || exit 2
# A git repo of its own (one commit), so tests that ask git about the repo, or run
# prove.sh again inside it, work there too.
{ git init -q && git add -A && git -c user.name=prove -c user.email=prove@example.invalid commit -qm copy; } >/dev/null 2>&1 \
	|| { echo "✘ prove: couldn't make the copy a git repo" >&2; exit 2; }
"$mutate" "$spec" "$copy/.prove-work"
