#!/usr/bin/env bash
# Run a plugin's regression evals (plugins/<plugin>/evals/) with `claude plugin eval`
# and say which cases failed. Run it before releasing a plugin that has a suite.
#
# Usage:
#   scripts/run-evals.sh [<plugin> | <plugin dir>] [-- <extra claude plugin eval flags>]
#   scripts/run-evals.sh                      # kit-dev
#   scripts/run-evals.sh kit-dev -- --case 'run-locally-*' --runs 1
#   scripts/run-evals.sh /scratch/kit-dev-broken    # a copy, to prove a case can fail
#
# Every run is a real model session billed to the account the claude CLI is logged in
# to (or ANTHROPIC_API_KEY): three runs of each case, about a dollar for kit-dev on the
# default model. KIT_EVAL_MAX_USD (default 5) is a hard ceiling.
#
# What the flags below mean, from `claude plugin eval --help` and the "Test plugins
# with evals" docs page:
#   --scaffold        run each case's fixture.sh (it writes a small profile into the
#                     empty workspace). Those scripts run as you: read a new one first.
#   --trust-plugin    no first-run trust prompt; this is our own plugin.
#   --ablation none   one arm, with the plugin. The default also runs every case
#                     without it and then leaves "the skill fired" out of the score.
#   --no-publish      keep the HTML report local.
# No Bash, Write, or Edit is granted, so a run can read the fixture and load skills but
# can't run or change anything: cases grade the commands a skill makes the agent
# propose, not their effects. Real execution is what a trial run is for (CLAUDE.md,
# "Before opening a PR").
#
# Environment:
#   KIT_EVAL_MODEL    model under test (default: the sonnet alias, so every run uses
#                     the same tier; give a full model id to pin it exactly)
#   KIT_EVAL_RUNS     runs per case (default 3; a case passes only if every run does)
#   KIT_EVAL_MAX_USD  cost ceiling in dollars (default 5)
#   KIT_EVAL_OUT      where results go (default: a new directory under $TMPDIR); an
#                     earlier run's result.json and eval.log there are replaced
#
# Exit: 0 every case passed; 1 a case failed, couldn't load, or none matched; 2 the
# suite couldn't run or didn't finish (no claude CLI, no jq, no suite, no result).
set -uo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
target=kit-dev
if [ $# -gt 0 ] && [ "$1" != "--" ]; then target=$1; shift; fi
if [ $# -gt 0 ]; then
	[ "$1" = "--" ] || { echo "usage: run-evals.sh [<plugin> | <plugin dir>] [-- <claude plugin eval flags>]" >&2; exit 2; }
	shift
fi
case "$target" in
	*/*) dir=${target%/} ;;
	*) dir=$root/plugins/$target ;;
esac
[ -f "$dir/.claude-plugin/plugin.json" ] || { echo "✘ run-evals: $dir isn't a plugin (no .claude-plugin/plugin.json)" >&2; exit 2; }
[ -d "$dir/evals" ] || { echo "✘ run-evals: $dir has no evals/ directory" >&2; exit 2; }
command -v jq >/dev/null || { echo "✘ run-evals: needs jq" >&2; exit 2; }
claude_bin=$(command -v "$root/node_modules/.bin/claude" || command -v claude || true)
[ -n "$claude_bin" ] || { echo "✘ run-evals: needs the claude CLI (npm ci installs the pinned one)" >&2; exit 2; }

if [ -n "${KIT_EVAL_OUT:-}" ]; then
	out=$KIT_EVAL_OUT; mkdir -p "$out" || exit 2
else
	tmp=${TMPDIR:-/tmp}; out=$(mktemp -d "${tmp%/}/kit-evals.XXXXXX") || exit 2
fi

rm -f "$out/result.json" "$out/eval.log" || exit 2   # never report an earlier run's result
echo "Evals: $dir (model ${KIT_EVAL_MODEL:-sonnet}, ${KIT_EVAL_RUNS:-3} runs per case, ceiling \$${KIT_EVAL_MAX_USD:-5})" >&2
"$claude_bin" plugin eval "$dir" \
	--scaffold --trust-plugin --no-publish --ablation none \
	--model "${KIT_EVAL_MODEL:-sonnet}" --runs "${KIT_EVAL_RUNS:-3}" --concurrency 4 \
	--max-cost-usd "${KIT_EVAL_MAX_USD:-5}" \
	--output-dir "$out" --json "$out/result.json" "$@" </dev/null >"$out/eval.log" 2>&1
rc=$?

if [ ! -s "$out/result.json" ]; then
	cat "$out/eval.log" >&2
	echo "✘ run-evals: no result was written (claude plugin eval exit $rc); log: $out/eval.log" >&2
	exit 2
fi
# One line per case, and every grader that failed in any run.
jq -r '
	.cases[]
	| "\(if .aggregates.score >= 1 then "✔" else "✘" end) \(.name)  \((.aggregates.score * 100 | round) / 100)",
	  ( [ .arms.with[]? | .error // empty ] | unique[] | "      run error: \(.)" ),
	  ( [ .arms.with[]? | .graders[]? | select(.scored != false and (.passed | not)) | "\(.name): \(.explanation // "")" ]
	    | group_by(.)[] | "      \(length)x \(.[0])" )
' "$out/result.json" || { echo "✘ run-evals: couldn't read $out/result.json" >&2; exit 2; }
grep -E "^(✗|Couldn't load)" "$out/eval.log" >&2 || true
summary=$(jq -r '"\(.aggregates.casesPassed)/\(.aggregates.casesTotal) cases passed, $\((.costUsd // 0) * 100 | round / 100), claude \(.claudeVersion // "?")\(if .partial then "  PARTIAL: \(.partialReason // "stopped early")" else "" end)"' "$out/result.json")
echo "$summary. Results and report: $out" >&2
if [ "$(jq -r '.aggregates.casesTotal // 0' "$out/result.json")" = 0 ]; then
	echo "✘ run-evals: no case ran (a --case or --tag filter that matches nothing?)" >&2
	exit 1
fi

case $rc in
	0) exit 0 ;;
	1) exit 1 ;;
	*) echo "✘ run-evals: the suite didn't finish (claude plugin eval exit $rc); see $out/eval.log" >&2; exit 2 ;;
esac
