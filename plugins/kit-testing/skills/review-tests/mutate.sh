#!/usr/bin/env bash
# Run manual mutation checks safely: apply each mutation by exact string, run its test,
# restore the file, and prove the restore is byte-identical.
#
# Usage: mutate.sh <spec-file>
#
# Spec file: one mutation per line, four TAB-separated fields:
#   <file> <TAB> <old text> <TAB> <new text> <TAB> <test command>
# Blank lines and lines starting with # are ignored. <old text> must occur in <file>
# exactly once (the whole spec is checked before anything runs). <new text> may be
# empty, which deletes <old text>. Both are literal, single-line strings: no regex, no
# escapes. The test command runs with bash -c from the current directory.
#
# Output: a Markdown table, one row per mutation. "killed" means the test failed under
# the mutation, which is what you want. "SURVIVED" means it still passed, so the test
# can't detect that change. Each run's output is saved; read it to confirm a kill came
# from an assertion, not a compile or import error. The logs stay in a temp directory
# (printed at the end) until you delete it.
#
# Exit: 0 all killed, 1 any survived, 2 bad spec (nothing was changed), 3 a restore
# failed (the backup's path is printed; restore it by hand).
set -uo pipefail

[ $# -eq 1 ] && [ -f "$1" ] || { echo "usage: mutate.sh <spec-file>" >&2; exit 2; }
spec=$1
work=$(mktemp -d "${TMPDIR:-/tmp}/mutate.XXXXXX") || exit 2
backup="" target=""

restore() {
	[ -n "$backup" ] || return 0
	if ! { cp -p "$backup" "$target" && cmp -s "$backup" "$target"; }; then
		echo "✘ restore of $target failed; the original is at $backup" >&2
		exit 3
	fi
	backup=""
}
trap 'restore' EXIT
trap 'restore; exit 130' INT TERM

# Count literal occurrences of $2 in $1 (both strings).
occurrences() {
	local haystack=$1 needle=$2 stripped
	stripped=${haystack//"$needle"/}
	echo $(( (${#haystack} - ${#stripped}) / ${#needle} ))
}

# Read the spec, and validate every line before touching anything.
files=() olds=() news=() cmds=()
n=0 bad=0
while IFS= read -r line || [ -n "$line" ]; do
	n=$((n + 1))
	case "$line" in '' | '#'*) continue ;; esac
	# Split on single TABs by hand: `read` treats a TAB as whitespace and would merge
	# two TABs in a row, losing an empty <new text>.
	tab=$'\t' fields=() rest=$line
	while [[ $rest == *"$tab"* ]]; do fields+=("${rest%%"$tab"*}"); rest=${rest#*"$tab"}; done
	fields+=("$rest")
	f=${fields[0]} old=${fields[1]:-} new=${fields[2]:-} cmd=${fields[3]:-}
	if [ ${#fields[@]} -ne 4 ] || [ -z "$cmd" ]; then
		echo "✘ line $n: expected 4 TAB-separated fields" >&2; bad=1; continue
	fi
	if [ ! -f "$f" ]; then echo "✘ line $n: no such file: $f" >&2; bad=1; continue; fi
	if [ -z "$old" ]; then echo "✘ line $n: old text is empty" >&2; bad=1; continue; fi
	content=$(cat "$f"; printf x); content=${content%x}
	count=$(occurrences "$content" "$old")
	if [ "$count" -ne 1 ]; then
		echo "✘ line $n: old text occurs $count times in $f (must be exactly 1)" >&2
		bad=1; continue
	fi
	files+=("$f"); olds+=("$old"); news+=("$new"); cmds+=("$cmd")
done <"$spec"
[ $bad -eq 0 ] || { echo "spec rejected; nothing was changed" >&2; exit 2; }
[ ${#files[@]} -gt 0 ] || { echo "spec has no mutations" >&2; exit 2; }

echo "| # | File | Mutation | Result | Log |"
echo "|---|---|---|---|---|"
survived=0
for i in "${!files[@]}"; do
	target=${files[$i]}
	backup="$work/backup-$i"
	cp -p "$target" "$backup" || exit 3
	content=$(cat "$target"; printf x); content=${content%x}
	# Quoted pattern and replacement: literal, and & in the replacement isn't special.
	printf '%s' "${content/"${olds[$i]}"/"${news[$i]}"}" >"$target"
	log="$work/run-$i.log"
	if bash -c "${cmds[$i]}" >"$log" 2>&1; then
		result="SURVIVED"; survived=1
	else
		result="killed"
	fi
	restore
	# shellcheck disable=SC2016  # the backticks are Markdown, not command substitution
	printf '| %s | `%s` | `%s` → `%s` | %s | %s |\n' \
		"$((i + 1))" "$target" "${olds[$i]}" "${news[$i]}" "$result" "$log"
done
rm -f "$work"/backup-*
echo "Logs: $work (delete it when you're done)" >&2
[ $survived -eq 0 ]
