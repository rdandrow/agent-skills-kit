#!/usr/bin/env bash
# Run manual mutation checks safely: apply each mutation by exact string, run its test,
# restore the file, and prove the restore is byte-identical.
#
# Usage: mutate.sh <spec-file> [<work-dir>]
#
# Spec file: one mutation per line, four TAB-separated fields:
#   <file> <TAB> <old text> <TAB> <new text> <TAB> <test command>
# Blank lines and lines starting with # are ignored. <old text> must occur in <file>
# exactly once (overlapping matches count). <new text> may be empty, which deletes
# <old text>. Both are literal, single-line strings: no regex, no escapes. The test
# command runs with bash -c from the current directory, and must PASS on the unmutated
# code: each distinct command is run once first, and the spec is rejected if it fails.
#
# <work-dir> holds backups and logs (default: a new directory under $TMPDIR). Use the
# session scratchpad. Its path is printed before anything changes, so an interrupted
# run can always be restored by hand.
#
# Output: a Markdown table, one row per mutation. "killed" means the test failed under
# the mutation, which is what you want. "SURVIVED" means it still passed, so the test
# can't detect that change. "killed?" is a kill to look at first: its log has text that
# usually means the code didn't parse, compile, or load (a syntax, type, or
# module-not-found error) and that the same command's passing run didn't print. If the
# test never ran, the mutation proves nothing: rewrite it so the code still builds.
# If the test command IS a compile, type, or build gate, that error is the kill, and
# it's fine. It's a hint from common error text in a few languages, not a verdict, so
# it doesn't change the exit code, and a plain "killed" still needs its log read.
#
# After the last mutation each distinct test command runs once more on the restored
# code. That proves the suite is green again and rebuilds anything the command builds,
# so build output on disk doesn't come from the last mutation.
#
# Exit: 0 all killed, 1 any survived, 2 bad spec or a baseline command failed (nothing
# was changed), 3 a backup or restore failed, or a test command fails on the restored
# code (the message says what to do).
set -uo pipefail

[ $# -ge 1 ] && [ $# -le 2 ] && [ -f "$1" ] || { echo "usage: mutate.sh <spec-file> [<work-dir>]" >&2; exit 2; }
spec=$1
if [ $# -eq 2 ]; then
	work=${2%/}; mkdir -p "$work" || exit 2
	work=$(mktemp -d "$work/mutate.XXXXXX") || exit 2
else
	tmp=${TMPDIR:-/tmp}; work=$(mktemp -d "${tmp%/}/mutate.XXXXXX") || exit 2
fi
echo "Work dir (backups and logs): $work" >&2
backup="" target=""

restore() {
	[ -n "$backup" ] || return 0
	# Plain cp, not cp -p: the restored file must get a fresh mtime, or build tools that
	# compare mtimes keep the output they built from the mutated source.
	if ! { cp "$backup" "$target" && cmp -s "$backup" "$target"; }; then
		echo "✘ restore of $target failed; copy $backup over it by hand" >&2
		exit 3
	fi
	backup=""
}
trap 'restore' EXIT
trap 'restore; exit 130' INT TERM

# Read a file into $REPLY exactly, trailing newlines included. (Not via $(...), which
# would strip them.)
slurp() { local c; c=$(cat "$1"; printf x); REPLY=${c%x}; }

# Echo 0, 1, or 2 (meaning "more than once") for literal $2 in $1. Overlapping matches
# count: after the first match, search again from one character past where it starts.
occurrences() {
	local hay=$1 needle=$2 before rest
	[[ $hay == *"$needle"* ]] || { echo 0; return; }
	before=${hay%%"$needle"*}
	rest=${hay:$((${#before} + 1))}
	if [[ $rest == *"$needle"* ]]; then echo 2; else echo 1; fi
}

# Markdown table cell: escape | so it can't split the row.
cell() { printf '%s' "${1//|/\\|}"; }

# Read the spec, and validate every line before touching anything.
files=() olds=() news=() cmds=()
n=0 bad=0 tab=$'\t'
while IFS= read -r line || [ -n "$line" ]; do
	n=$((n + 1))
	case "$line" in '' | '#'*) continue ;; esac
	# Split on single TABs by hand: `read` treats a TAB as whitespace and would merge
	# two TABs in a row, losing an empty <new text>.
	fields=() rest=$line
	while [[ $rest == *"$tab"* ]]; do fields+=("${rest%%"$tab"*}"); rest=${rest#*"$tab"}; done
	fields+=("$rest")
	f=${fields[0]} old=${fields[1]:-} new=${fields[2]:-} cmd=${fields[3]:-}
	if [ ${#fields[@]} -ne 4 ] || [ -z "$cmd" ]; then
		echo "✘ line $n: expected 4 TAB-separated fields" >&2; bad=1; continue
	fi
	if [ ! -f "$f" ]; then echo "✘ line $n: no such file: $f" >&2; bad=1; continue; fi
	if [ -z "$old" ]; then echo "✘ line $n: old text is empty" >&2; bad=1; continue; fi
	slurp "$f"
	case $(occurrences "$REPLY" "$old") in
		0) echo "✘ line $n: old text not found in $f" >&2; bad=1; continue ;;
		2) echo "✘ line $n: old text occurs more than once in $f (must be exactly 1)" >&2; bad=1; continue ;;
	esac
	files+=("$f"); olds+=("$old"); news+=("$new"); cmds+=("$cmd")
done <"$spec"
[ $bad -eq 0 ] || { echo "spec rejected; nothing was changed" >&2; exit 2; }
[ ${#files[@]} -gt 0 ] || { echo "spec has no mutations" >&2; exit 2; }

# Each distinct test command must pass on the unmutated code. Otherwise a typo, a
# missing env var, or an already-failing test would make every mutation look killed.
checked=$'\n'
distinct=()   # index of the first mutation that uses each distinct command
for i in "${!cmds[@]}"; do
	case "$checked" in *$'\n'"${cmds[$i]}"$'\n'*) continue ;; esac
	checked+="${cmds[$i]}"$'\n'
	distinct+=("$i")
	if ! bash -c "${cmds[$i]}" >"$work/baseline-$i.log" 2>&1; then
		echo "✘ test command fails on the unmutated code: ${cmds[$i]}" >&2
		echo "  see $work/baseline-$i.log; nothing was changed" >&2
		exit 2
	fi
done

echo "| # | File | Mutation | Result | Log |"
echo "|---|---|---|---|---|"
# Error text that usually means the mutated code never ran: it didn't parse, compile,
# or load. Matched without regard to case. A hint, not a verdict (see the header).
not_run='syntax ?error|parse ?error|unexpected token|indentationerror|transform failed|failed to (resolve|parse|compile)|could not (resolve|compile)|cannot find module|module not found|modulenotfounderror|importerror|error TS[0-9]+|error\[E[0-9]+\]|compilation (failed|error)|cannot find symbol|fatal error'
# The baseline log of the command mutation $1 uses (the first mutation with that command).
baseline_log() {
	local j
	for j in "${distinct[@]}"; do
		[ "${cmds[$j]}" = "${cmds[$1]}" ] && { echo "$work/baseline-$j.log"; return; }
	done
}
survived=0 doubtful=0
for i in "${!files[@]}"; do
	target=${files[$i]}
	if ! cp -p "$target" "$work/backup-$i"; then
		echo "✘ couldn't back up $target; it was not changed" >&2
		exit 3
	fi
	backup="$work/backup-$i"
	slurp "$target"; content=$REPLY
	# Split around the one match instead of ${var/old/new}: on bash 3.2 a quoted
	# replacement keeps its quotes, and bash 5.2 treats & in it specially.
	prefix=${content%%"${olds[$i]}"*}
	suffix=${content#*"${olds[$i]}"}
	printf '%s' "$prefix${news[$i]}$suffix" >"$target"
	log="$work/run-$i.log"
	if bash -c "${cmds[$i]}" >"$log" 2>&1; then
		result="SURVIVED"; survived=1
	elif grep -Eiq "$not_run" "$log" && ! grep -Eiq "$not_run" "$(baseline_log "$i")"; then
		result="killed?"; doubtful=1
	else
		result="killed"
	fi
	restore
	# shellcheck disable=SC2016  # the backticks are Markdown, not command substitution
	printf '| %s | `%s` | `%s` → `%s` | %s | %s |\n' "$((i + 1))" "$(cell "$target")" \
		"$(cell "${olds[$i]}")" "$(cell "${news[$i]}")" "$result" "$log"
done
rm -f "$work"/backup-*
# Once more on the restored code: proves it's green again, and rebuilds what the
# command builds, so nothing on disk is left over from the last mutation.
for j in "${distinct[@]}"; do
	if ! bash -c "${cmds[$j]}" >"$work/after-$j.log" 2>&1; then
		echo "✘ after the restore, the test command fails: ${cmds[$j]}" >&2
		echo "  see $work/after-$j.log. The source files are restored; rebuild or clean by hand before trusting any output." >&2
		exit 3
	fi
done
echo "Logs: $work (delete it when you're done)" >&2
[ $doubtful -eq 0 ] || echo "killed? = that log shows a syntax, compile, or import error the passing run didn't. If the test never ran, rewrite the mutation; if the command is itself a compile or build gate, it's a real kill." >&2
[ $survived -eq 0 ]
