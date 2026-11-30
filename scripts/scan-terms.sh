#!/usr/bin/env bash
# Scan files (or stdin) for terms that must never be published from this repo: the
# names of consuming repos and products, listed one per line in the gitignored
# .forbidden-terms file at the repo root.
#
# Usage:
#   scripts/scan-terms.sh <file>...     # scan files
#   scripts/scan-terms.sh -             # scan stdin (a PR body, a `git log -p`)
#
# .forbidden-terms format: one term per line. Text after `#` is a comment, blank
# lines are skipped, and surrounding whitespace is trimmed. Matching is literal,
# whole-word, and case-insensitive.
#
# Use this for every scan, including PR titles and bodies before `gh pr create`.
# Don't hand-type `grep -f .forbidden-terms`: grep reads each raw line as a pattern, so
# a line with an inline comment (`term  # note`) never matches its term.
#
# Exit: 0 nothing found, 1 a term was found (each match is printed), 2 the scan
# couldn't run (no .forbidden-terms, no terms in it, bad arguments, unreadable file).
# A missing terms file is an error, not a pass: the scan must fail closed.
set -uo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
terms_file=${FORBIDDEN_TERMS_FILE:-$root/.forbidden-terms}

[ $# -ge 1 ] || { echo "usage: scan-terms.sh <file>... | -" >&2; exit 2; }
if [ ! -f "$terms_file" ]; then
	echo "✘ scan-terms: no $terms_file. Create it (one consuming-repo or product name per line; see CLAUDE.md)." >&2
	exit 2
fi

# Clean term list: strip comments and surrounding whitespace (pure bash: `xargs` would
# mangle quotes), drop blanks.
patterns=$(mktemp "${TMPDIR:-/tmp}/scan-terms.XXXXXX") || exit 2
trap 'rm -f "$patterns"' EXIT
while IFS= read -r line || [ -n "$line" ]; do
	line=${line%%#*}
	line=${line#"${line%%[![:space:]]*}"}
	line=${line%"${line##*[![:space:]]}"}
	[ -n "$line" ] && printf '%s\n' "$line"
done <"$terms_file" >"$patterns"
if [ ! -s "$patterns" ]; then
	echo "✘ scan-terms: $terms_file has no terms" >&2
	exit 2
fi

status=0
for target in "$@"; do
	if [ "$target" = "-" ]; then
		label="(stdin)"
		out=$(grep -niwF -f "$patterns" -) ; rc=$?
	else
		[ -r "$target" ] || { echo "✘ scan-terms: can't read $target" >&2; exit 2; }
		label=$target
		out=$(grep -niwF -f "$patterns" -- "$target") ; rc=$?
	fi
	case $rc in
		0) while IFS= read -r hit; do printf '%s:%s\n' "$label" "$hit"; done <<<"$out"; status=1 ;;
		1) ;;
		*) echo "✘ scan-terms: grep failed on $label" >&2; exit 2 ;;
	esac
done
[ $status -eq 0 ] || echo "✘ forbidden term found (above). Remove it before publishing." >&2
exit $status
