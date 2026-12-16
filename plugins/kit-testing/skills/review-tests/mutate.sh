#!/usr/bin/env bash
# Run manual mutation checks safely: apply each mutation by exact string, run its test,
# restore the file, and prove the restore is byte-identical.
#
# Usage: mutate.sh <spec-file> [<work-dir>]
#
# Spec file: one mutation per line, four TAB-separated fields, and an optional fifth:
#   <file> <TAB> <old text> <TAB> <new text> <TAB> <test command> [<TAB> <match number>]
# Blank lines and lines starting with # are ignored. Without a match number, <old text>
# must occur in <file> exactly once. With one (N, a whole number from 1), it may occur
# several times, and the Nth match from the top of the file is mutated: for one of
# several identical lines. Overlapping matches count either way. <new text> may be
# empty, which deletes <old text>. Both are literal, single-line strings: no regex, no
# escapes, and no TAB (it separates the fields; leave leading indentation out). The test
# command runs with bash -c from the current directory, and must PASS on the unmutated
# code: each distinct command is run once first, and the spec is rejected if it fails.
# That is its exit code alone: a command whose name filter matches no test can exit 0.
#
# Each run makes its own directory, mutate.XXXXXX, under <work-dir> (default: under
# $TMPDIR), for backups, logs, and the summary. Use the session scratchpad. Its path is
# printed before anything changes, so an interrupted run can always be restored by
# hand.
#
# Output: a Markdown table on stdout, one row per mutation, and the same results in
# summary.tsv in the run's directory (TAB-separated: number, file, result, log; a header
# row first), whose path is printed on stderr when it's created. A run that exits
# early leaves the rows written so far, so check the exit code before trusting it. Use the TSV to script on the results: the table's
# cells escape | as \|, which a split on | would cut. In both, "killed" means the test
# failed under the mutation, which is what you want. "SURVIVED" means it still passed,
# so the test can't detect that change. "killed?" is a kill to look at first: its log has text that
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
# Exit: 0 all killed, 1 any survived, 2 bad spec, a baseline command failed, or a test
# command rewrote a spec'd file before its mutation (nothing is left changed), 3 a backup or restore failed, or a test command fails on the restored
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

# Find match $3 (1-based) of literal $2 in $1, overlapping matches included. Set
# $START to its offset and $COUNT to $3; with fewer matches, START is -1 and COUNT is
# how many there are. Stops at match $3, so a common line doesn't cost a full scan.
START=-1 COUNT=0
matches() {
	local hay=$1 needle=$2 want=$3 offset=0 before
	START=-1 COUNT=0
	while [[ $hay == *"$needle"* ]]; do
		before=${hay%%"$needle"*}
		COUNT=$((COUNT + 1))
		if [ "$COUNT" -eq "$want" ]; then START=$((offset + ${#before})); return; fi
		offset=$((offset + ${#before} + 1))
		hay=${hay:$((${#before} + 1))}
	done
}

# Markdown table cell: escape | so it can't split the row.
cell() { printf '%s' "${1//|/\\|}"; }

# Read the spec, and validate every line before touching anything.
files=() olds=() news=() cmds=() nths=()
n=0 bad=0 tab=$'\t'
while IFS= read -r line || [ -n "$line" ]; do
	n=$((n + 1))
	case "$line" in '' | '#'*) continue ;; esac
	# Split on single TABs by hand: `read` treats a TAB as whitespace and would merge
	# two TABs in a row, losing an empty <new text>.
	fields=() rest=$line
	while [[ $rest == *"$tab"* ]]; do fields+=("${rest%%"$tab"*}"); rest=${rest#*"$tab"}; done
	fields+=("$rest")
	f=${fields[0]} old=${fields[1]:-} new=${fields[2]:-} cmd=${fields[3]:-} nth=${fields[4]:-}
	if [ ${#fields[@]} -lt 4 ] || [ ${#fields[@]} -gt 5 ] || [ -z "$cmd" ]; then
		echo "✘ line $n: expected 4 or 5 TAB-separated fields" >&2; bad=1; continue
	fi
	if [ ${#fields[@]} -eq 5 ] && ! [[ $nth =~ ^[1-9][0-9]{0,5}$ ]]; then
		echo "✘ line $n: match number must be a whole number from 1: $nth" >&2; bad=1; continue
	fi
	if [ ! -f "$f" ]; then echo "✘ line $n: no such file: $f" >&2; bad=1; continue; fi
	if [ -z "$old" ]; then echo "✘ line $n: old text is empty" >&2; bad=1; continue; fi
	slurp "$f"
	if [ -z "$nth" ]; then
		case $(occurrences "$REPLY" "$old") in
			0) echo "✘ line $n: old text not found in $f" >&2; bad=1; continue ;;
			2) echo "✘ line $n: old text occurs more than once in $f (must be exactly 1, or pick one with a 5th field, its match number)" >&2; bad=1; continue ;;
		esac
	else
		matches "$REPLY" "$old" "$nth"
		if [ "$COUNT" -eq 0 ]; then
			echo "✘ line $n: old text not found in $f" >&2; bad=1; continue
		elif [ "$START" -lt 0 ]; then
			echo "✘ line $n: old text occurs $COUNT times in $f; there is no match $nth" >&2; bad=1; continue
		fi
	fi
	# The file as checked: a test command that rewrites it later must not get a mutation
	# applied to text this check never saw.
	cp "$f" "$work/checked-${#files[@]}" || { echo "✘ couldn't copy $f to $work; nothing was changed" >&2; exit 2; }
	files+=("$f"); olds+=("$old"); news+=("$new"); cmds+=("$cmd"); nths+=("$nth")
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
summary="$work/summary.tsv"
printf '#\tfile\tresult\tlog\n' >"$summary" || { echo "✘ couldn't write $summary; nothing was changed" >&2; exit 2; }
echo "Summary (TSV): $summary" >&2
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
	if ! cmp -s "$work/checked-$i" "$target"; then
		echo "✘ $target changed after the spec was checked (did a test command rewrite it?); mutation $((i + 1)) wasn't applied, and earlier ones are restored" >&2
		exit 2
	fi
	if ! cp -p "$target" "$work/backup-$i"; then
		echo "✘ couldn't back up $target; it was not changed" >&2
		exit 3
	fi
	backup="$work/backup-$i"
	slurp "$target"; content=$REPLY
	# Split around the match by offset instead of ${var/old/new}: on bash 3.2 a quoted
	# replacement keeps its quotes, and bash 5.2 treats & in it specially. The file is
	# byte-identical to the one validation found match ${nths[$i]:-1} in (cmp above).
	matches "$content" "${olds[$i]}" "${nths[$i]:-1}"
	[ "$START" -ge 0 ] || { echo "✘ internal: match ${nths[$i]:-1} vanished from $target; it is restored" >&2; exit 3; }
	prefix=${content:0:$START}
	suffix=${content:$((START + ${#olds[$i]}))}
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
	which=""; [ -z "${nths[$i]}" ] || which=" (match ${nths[$i]})"
	# shellcheck disable=SC2016  # the backticks are Markdown, not command substitution
	printf '| %s | `%s` | `%s` → `%s`%s | %s | %s |\n' "$((i + 1))" "$(cell "$target")" \
		"$(cell "${olds[$i]}")" "$(cell "${news[$i]}")" "$which" "$result" "$log"
	printf '%s\t%s\t%s\t%s\n' "$((i + 1))" "$target" "$result" "$log" >>"$summary"
done
rm -f "$work"/backup-* "$work"/checked-*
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
