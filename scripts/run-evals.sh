#!/usr/bin/env bash
# Run a suite of regression evals with `claude plugin eval` and say which cases failed:
# one plugin's (plugins/<plugin>/evals/), or the cross-plugin suite (evals/ at the
# repo root), whose cases load several plugins at once. Run a plugin's suite before
# releasing it, the cross-plugin suite before releasing a change to a skill's
# description (what decides which skill loads), and every suite when the pinned CLI
# is bumped (it runs the evals and loads the skills).
#
# Usage:
#   scripts/run-evals.sh [<plugin> | cross-plugin | <dir>] [-- <extra claude plugin eval flags>]
#   scripts/run-evals.sh --unstamped [--dry-run]
#   scripts/run-evals.sh                      # kit-dev
#   scripts/run-evals.sh kit-dev -- --case 'run-locally-*' --runs 1
#   scripts/run-evals.sh cross-plugin         # evals/ at the repo root
#   scripts/run-evals.sh /scratch/kit-dev-broken    # a copy of a plugin, to prove a case can fail
#   scripts/run-evals.sh /scratch/kit-copy          # a copy of the repo: its cross-plugin suite
#   scripts/run-evals.sh --unstamped [--dry-run]    # every suite that still needs its run
#
# --unstamped runs, one after another, each suite the pre-push hook would warn about:
# its content in the working tree differs from where the branch left the default
# branch of the remote it is pushed to, and no stamp (below) matches it. Not every suite without a stamp: a new clone
# has none. Then one summary: each suite's pass line and cost, the total, and what is
# still owed. With nothing to run it says so and exits 0. --dry-run lists the suites
# and runs nothing. Each suite gets the full run (no flags after --; the environment
# below applies to every one, the cost ceiling to each suite on its own), with its
# results in a directory of its own (under KIT_EVAL_OUT when that's set). The hook and
# this flag get the list from one function, eval_suite_states in
# scripts/lib/eval-stamp.sh, and compare with the same remote's default branch: the
# one the branch is pushed to (its pushRemote, remote.pushDefault, or its remote; else
# origin). Like a run of one suite, it reads the checkout it runs in, so it lists what
# the hook named only for the branch checked out here, with nothing uncommitted: run
# it from a checkout of the pushed branch. A push to another remote by name can still
# differ, and the hook prints each suite's own command for that. With
# no default branch of the remote or origin to compare with (or no merge base with
# one), --dry-run lists every
# suite with no run on record and a real run refuses (exit 2), where the hook would
# compare with the commits the push sits on: run the suites by name. A suite that doesn't finish, or
# Ctrl-C, stops the list: no further suite is started, and the summary covers the ones
# that ran. Exit: the worst of the runs', or 130 when interrupted.
#
# A directory target is a plugin (it has .claude-plugin/plugin.json) or a kit root (it
# has plugins/), and either way holds an evals/ directory. A case can load only
# plugins under the directory the run is given (the CLI's "containment root": found
# by experiment on 2.1.332 and in its error text, not in its docs), so a case that
# needs two plugins can't live inside one of them. A cross-plugin case names them in
# its prompt.md frontmatter, relative to the case's own directory:
#   plugins: ["../../plugins/kit-dev", "../../plugins/kit-testing"]
# and carries the tag cross-plugin. A run against a kit root also finds the suites
# inside its plugins (observed on 2.1.332: it ran kit-dev's cases too), so this script
# runs only the cases with that tag, and refuses to start if a case under the root's
# evals/ (any directory there with a case.yaml or a prompt.md) lacks it: an untagged
# case would be skipped without a word. The tag is read from one line of prompt.md's
# frontmatter, "tags: [cross-plugin, …]", quoted or not. Narrow a cross-plugin run
# with --case, never --tag: a second tag adds cases.
#
# Every run is a real model session billed to the account the claude CLI is logged in
# to (or ANTHROPIC_API_KEY): three runs of each case, about a quarter a case on the
# default model (about eight dollars for kit-dev, about fifteen for every suite, judge included). KIT_EVAL_MAX_USD (default 12, with room above kit-dev's) is a hard ceiling.
#
# What the flags below mean, from `claude plugin eval --help` and the "Test plugins
# with evals" docs page:
#   --scaffold        run each case's fixture.sh (it writes a small profile into the
#                     empty workspace). Those scripts run as you: read a new one first.
#   --trust-plugin    no first-run trust prompt; this is our own plugin.
#   --ablation none   one arm, with the plugin. The default also runs every case
#                     without it and then leaves "the skill fired" out of the score.
#   --no-publish      keep the HTML report local.
#   --keep-temp       keep each run's scratch directory, which holds its trace (what
#                     the agent said and did). The CLI removes them otherwise, and a
#                     run that failed could then only be guessed at: one case failed a
#                     run in three twice, and nothing was left to say whether the
#                     skill, the case, or the judge was at fault. This script copies
#                     each failed run's trace into <results>/failed-traces/ and then
#                     removes the scratch directories itself, unless the caller passed
#                     --keep-temp after "--" (then they all stay, and it says where).
# No Bash, Write, or Edit is granted (a case may list other tools: one kit-agents case
# takes the agent tool, and its read-only sub-agent really runs), so a run can read the fixture and load skills but
# can't run or change anything: cases grade the commands a skill makes the agent
# propose, not their effects. Real execution is what a trial run is for (CLAUDE.md,
# "Before opening a PR").
#
# Environment:
#   KIT_EVAL_MODEL    model under test (default: the sonnet alias, so every run uses
#                     the same tier; give a full model id to pin it exactly)
#   KIT_EVAL_JUDGE_MODEL  model that grades the cases with an llm grader (default: the
#                     sonnet alias, not the CLI's own default, haiku: that one marked
#                     right plans wrong often enough to fail a good release run)
#   KIT_EVAL_RUNS     runs per case (default 3; a case passes only if every run does)
#   KIT_EVAL_MAX_USD  cost ceiling in dollars (default 12)
#   KIT_EVAL_OUT      where results go (default: a new directory under $TMPDIR); an
#                     earlier run's result.json, eval.log, and failed-traces/ there
#                     are replaced
#   KIT_EVAL_CLAUDE   the claude CLI to run (default: the one `npm ci` pinned, else
#                     the one on PATH). The script's tests point it at a stub, so they
#                     never start a billed run.
#   KIT_EVAL_STAMPS   where stamps go (default: kit-eval-stamps in the shared git dir)
#
# A stamp: when every case passes, the run records the id of the content it covered
# (scripts/lib/eval-stamp.sh says what that is), and the pre-push hook then stays
# quiet about that suite for that content. No stamp is written, and the run says why,
# for a narrowed run (any flag after -- but --keep-temp), fewer than three runs per case, a model
# or a judge other than the default (KIT_EVAL_MODEL, KIT_EVAL_JUDGE_MODEL: a cheaper
# tier passing, or another judge's verdict, isn't the release run), a partial
# result, a target that isn't this checkout's own suite (a scratch copy made to
# prove a case can fail must not vouch for the real plugin), or a suite whose files
# changed while the run was going (the id is taken before the run and again after).
#
# The run's first line names the script's own settings; flags after -- (but a lone
# --keep-temp) follow on a line of their own, "ℹ run-evals: flags after --: …", since
# they go to the CLI after those settings and may change one (--runs). A log quoted
# later, as scripts/test-plan-draft.sh quotes it, then says what the run was.
#
# Exit: 0 every case passed; 1 a case failed, couldn't load, or none matched; 2 the
# suite couldn't run or didn't finish (no claude CLI, no jq, no suite, no result).
set -uo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)

# --unstamped: every suite the pre-push hook would warn about, one after another.
if [ "${1:-}" = --unstamped ]; then
	shift
	dry=0
	if [ "${1:-}" = --dry-run ]; then dry=1; shift; fi
	[ $# -eq 0 ] || { echo "✘ run-evals: --unstamped takes only --dry-run after it: it runs whole suites, and a narrowed run leaves no stamp" >&2; exit 2; }
	command -v jq >/dev/null || { echo "✘ run-evals: needs jq" >&2; exit 2; }
	# shellcheck source=scripts/lib/eval-stamp.sh
	. "$root/scripts/lib/eval-stamp.sh" || exit 2
	top=$(git -C "$root" rev-parse --show-toplevel 2>/dev/null) || { echo "✘ run-evals: --unstamped needs a git checkout ($root isn't one): stamps are matched to its content" >&2; exit 2; }
	# A relative KIT_EVAL_OUT means the caller's directory, as in a plain run.
	case "${KIT_EVAL_OUT:-/}" in /*) ;; *) KIT_EVAL_OUT=$PWD/$KIT_EVAL_OUT ;; esac
	cd "$top" || exit 2
	stamps=$(eval_stamp_dir) || { echo "✘ run-evals: can't find the stamp directory" >&2; exit 2; }
	# The working tree as it is now, so a run made before the commit counts for it.
	tree=$(eval_worktree_tree "$top") || { echo "✘ run-evals: couldn't read the working tree's suites" >&2; exit 2; }
	# The remote this branch is pushed to, which is the one the hook is given: the
	# branch's pushRemote, remote.pushDefault, the branch's remote, else origin.
	cur=$(git symbolic-ref -q --short HEAD 2>/dev/null) || cur=""
	remote=""
	[ -z "$cur" ] || remote=$(git config --get "branch.$cur.pushRemote" 2>/dev/null) || remote=""
	[ -n "$remote" ] || remote=$(git config --get remote.pushDefault 2>/dev/null) || remote=""
	if [ -z "$remote" ] && [ -n "$cur" ]; then remote=$(git config --get "branch.$cur.remote" 2>/dev/null) || remote=""; fi
	case "$remote" in ""|.) remote=origin ;; esac
	# A remote with no refs here (just added, never fetched) is compared with origin's.
	[ -n "$(git for-each-ref --count=1 "refs/remotes/$remote/")" ] || remote=origin
	if base=$(eval_branch_base HEAD "$remote"); then
		since="since this branch left $remote's default branch (${base:0:7})"
	else
		# No default branch here, or none this branch shares history with (a shallow
		# clone, unrelated history): one wording for both, here and in the refusal.
		where=$remote; [ "$remote" = origin ] || where="$remote or origin"
		base=""; nobase="couldn't find where this branch left the default branch of $where (none here, or a shallow clone or unrelated history)"
		since="($nobase, so every suite with no run on record counts)"
	fi
	unstamped_now() { # the suites still to run, on one line; fails when one can't be read
		local states suite state todo=""
		# shellcheck disable=SC2086  # $base is one commit or nothing
		states=$(eval_suite_states "$1" "$stamps" $base) || return 1
		while IFS=$(printf '\t') read -r suite state _; do
			case "$state" in
				unstamped) todo="$todo $suite" ;;
				unreadable) echo "✘ run-evals: couldn't read suite $suite" >&2; return 1 ;;
			esac
		done <<<"$states"
		printf '%s\n' "$todo"
	}
	todo=$(unstamped_now "$tree") || exit 2
	if [ -z "$todo" ]; then
		echo "✔ run-evals: nothing to run: every suite is unchanged $since, or has a passing run on record for its content"
		exit 0
	fi
	echo "Changed $since, with no passing run on record:$todo"
	if [ "$dry" -eq 1 ]; then
		for suite in $todo; do echo "  would run: scripts/run-evals.sh $suite"; done
		echo "(dry run: nothing ran, and nothing was billed)"
		exit 0
	fi
	# Without a base every suite with no stamp is listed, which in a new clone is every
	# suite: too wide a guess to bill. The hook, in this case, compares with the commits
	# the push sits on.
	if [ -z "$base" ]; then
		echo "✘ run-evals: $nobase, so it can't say what this branch changed, and nothing ran: fetch origin (unshallow a shallow clone) and try again, or run each suite the hook named with scripts/run-evals.sh <suite>" >&2
		exit 2
	fi
	if [ -n "${KIT_EVAL_OUT:-}" ]; then
		outs=$KIT_EVAL_OUT; mkdir -p "$outs" || exit 2
	else
		tmp=${TMPDIR:-/tmp}; outs=$(mktemp -d "${tmp%/}/kit-evals.XXXXXX") || exit 2
	fi
	worst=0 lines="" cents=0 not_started="" interrupted=0
	# Ctrl-C stops the whole list, not just the suite that is running: the next one
	# would be another billed run. The trap only sets a flag (bash runs it once the
	# suite's own process has ended), so the summary of what already ran still prints.
	trap 'interrupted=1' INT
	for suite in $todo; do
		# So does a suite that didn't finish (no CLI, the ceiling):
		# what stopped it would likely stop the next, after billing some of it.
		if [ "$interrupted" -eq 1 ] || [ "$worst" -ge 2 ]; then not_started="$not_started $suite"; continue; fi
		echo
		rm -f "$outs/$suite/result.json"   # an earlier run's, when KIT_EVAL_OUT is reused: never its cost
		KIT_EVAL_OUT=$outs/$suite "$root/scripts/run-evals.sh" "$suite"; rc=$?
		res=$outs/$suite/result.json
		# A run cut short still spent what its result says.
		c=0
		if [ -s "$res" ]; then c=$(jq -r '(.costUsd // 0) * 100 | round' "$res" 2>/dev/null) || c=0; fi
		case "$c" in ""|*[!0-9]*) c=0 ;; esac
		cents=$((cents + c))
		if [ "$rc" -le 1 ] && [ -s "$res" ]; then
			# The cost from the cents above, as the total prints it ($1.50, not $1.5).
			if line=$(jq -r '"\(.aggregates.casesPassed)/\(.aggregates.casesTotal) cases passed"' "$res"); then
				line="$line, \$$((c / 100)).$(printf '%02d' $((c % 100)))"
			else
				line="its result couldn't be read"
			fi
		else
			line="didn't finish (exit $rc), \$$((c / 100)).$(printf '%02d' $((c % 100))) spent"
		fi
		if [ "$rc" -eq 0 ]; then mark="✔"; else mark="✘"; fi
		lines="$lines  $mark $suite: $line
"
		[ "$rc" -le "$worst" ] || worst=$rc
	done
	echo
	echo "Eval runs ($(wc -w <<<"$todo" | tr -d ' ') suite(s)). Results: $outs/<suite>"
	printf '%s' "$lines"
	[ "$interrupted" -eq 0 ] || echo "  ✘ interrupted: no further suite was started"
	# The reason goes with its cause: after Ctrl-C the line above already says it.
	if [ -n "$not_started" ] && [ "$interrupted" -eq 1 ]; then
		echo "  not started:$not_started"
	elif [ -n "$not_started" ]; then
		echo "  not started, after a suite that didn't finish:$not_started"
	fi
	printf '  total: $%d.%02d\n' $((cents / 100)) $((cents % 100))
	# Asked again, of the tree as it is now: a passing run that left no stamp (another
	# model, an edit during the run) is still owed.
	if tree=$(eval_worktree_tree "$top") && left=$(unstamped_now "$tree"); then
		if [ -n "$left" ]; then echo "  still with no passing run on record:$left"; else echo "  every suite now has a passing run on record for its content"; fi
	else
		echo "  ⚠ couldn't check the stamps again"; [ "$worst" -ge 2 ] || worst=2
	fi
	[ "$worst" -le 2 ] || worst=2
	[ "$interrupted" -eq 0 ] || worst=130
	exit "$worst"
fi

target=kit-dev
if [ $# -gt 0 ] && [ "$1" != "--" ]; then target=$1; shift; fi
if [ $# -gt 0 ]; then
	[ "$1" = "--" ] || { echo "usage: run-evals.sh [<plugin> | cross-plugin | <dir>] [-- <claude plugin eval flags>]" >&2; exit 2; }
	shift
fi
# Flags that narrow the run (any but --keep-temp, which only keeps more on disk).
extra_flags=0
for arg in "$@"; do [ "$arg" = --keep-temp ] || extra_flags=$((extra_flags + 1)); done
# shellcheck source=scripts/lib/eval-stamp.sh
. "$root/scripts/lib/eval-stamp.sh" || exit 2
case "$target" in
	cross-plugin) dir=$root ;;
	*/*) dir=${target%/} ;;
	*) dir=$root/plugins/$target ;;
esac
if [ -f "$dir/.claude-plugin/plugin.json" ]; then
	what="plugin"
elif [ -d "$dir/plugins" ]; then
	what="cross-plugin suite"
else
	echo "✘ run-evals: $dir is neither a plugin (no .claude-plugin/plugin.json) nor a kit root (no plugins/)" >&2; exit 2
fi
[ -d "$dir/evals" ] || { echo "✘ run-evals: $dir has no evals/ directory" >&2; exit 2; }
tag_args=()
if [ "$what" = "cross-plugin suite" ]; then
	# The CLI's --tag is repeatable and takes a case with ANY of the tags given (read in
	# 2.1.332's filter), so a caller's --tag beside ours would widen the run to the
	# plugins' own cases with that tag.
	for arg in "$@"; do
		case "$arg" in --tag | --tag=*) echo "✘ run-evals: no --tag with the cross-plugin suite (it would add cases, not narrow them): narrow with --case '<glob>'" >&2; exit 2 ;; esac
	done
	# Every case under the root's evals/, at any depth: a directory with a case.yaml or
	# a prompt.md. Each needs a prompt.md whose frontmatter has the tag on one line.
	untagged=""
	while IFS= read -r case_dir; do
		[ -n "$case_dir" ] || continue
		prompt=$case_dir/prompt.md
		# The tags line of the frontmatter (the part before the second "---").
		if [ ! -f "$prompt" ] || ! grep -Eq "[][ ,\"']cross-plugin[], \"']" \
			<<<"$(awk '/^---[ \t]*$/ { n++; next } n == 1 && /^tags:/ { print }' "$prompt")"; then
			untagged="$untagged ${case_dir#"$dir"/}"
		fi
	done < <(find "$dir/evals" \( -name results -o -name mocks \) -prune -o -type f \( -name case.yaml -o -name prompt.md \) -print 2>/dev/null \
		| sed 's#/[^/]*$##' | sort -u)
	[ -z "$untagged" ] || { echo "✘ run-evals: no cross-plugin tag in:$untagged. This run takes only cases with it, so these would be skipped: each case needs a prompt.md with \"tags: [cross-plugin, …]\" on one line of its frontmatter" >&2; exit 2; }
	tag_args=(--tag cross-plugin)
fi
command -v jq >/dev/null || { echo "✘ run-evals: needs jq" >&2; exit 2; }
if [ -n "${KIT_EVAL_CLAUDE:-}" ]; then
	claude_bin=$(command -v "$KIT_EVAL_CLAUDE" || true)
	[ -n "$claude_bin" ] || { echo "✘ run-evals: KIT_EVAL_CLAUDE isn't a command: $KIT_EVAL_CLAUDE" >&2; exit 2; }
	# Said out loud: a stray export would otherwise run something else in the CLI's place.
	echo "ℹ run-evals: running $claude_bin (KIT_EVAL_CLAUDE), not the pinned claude CLI" >&2
else
	claude_bin=$(command -v "$root/node_modules/.bin/claude" || command -v claude || true)
	[ -n "$claude_bin" ] || { echo "✘ run-evals: needs the claude CLI (npm ci installs the pinned one)" >&2; exit 2; }
fi

if [ -n "${KIT_EVAL_OUT:-}" ]; then
	out=$KIT_EVAL_OUT; mkdir -p "$out" || exit 2
else
	tmp=${TMPDIR:-/tmp}; out=$(mktemp -d "${tmp%/}/kit-evals.XXXXXX") || exit 2
fi

rm -rf "$out/result.json" "$out/eval.log" "$out/failed-traces" || exit 2   # never report an earlier run's result, or its traces
# own_content_id: the content id of this suite as the working tree has it now, when the
# target is this checkout's own suite; otherwise the reason there's none, and exit 1.
own_content_id() {
	local own here top tree
	here=$(cd "$dir" && pwd -P) || return 1
	top=$(git -C "$root" rev-parse --show-toplevel 2>/dev/null) || { echo "$root isn't a git checkout"; return 1; }
	top=$(cd "$top" && pwd -P) || return 1
	if [ "$what" = plugin ]; then suite=$(basename "$here"); own=$top/plugins/$suite; else suite=cross-plugin; own=$top; fi
	[ "$here" = "$own" ] || { echo "$dir isn't this checkout's own suite"; return 1; }
	if tree=$(eval_worktree_tree "$top") && (cd "$top" && eval_content_id "$tree" "$suite"); then return 0; fi
	echo "couldn't read the suite's content"; return 1
}
suite=""
id_before=$(own_content_id); id_rc=$?
own_content_id >/dev/null   # again, outside the substitution: it sets $suite
# The CLI's scratch directories (e- plus six characters) under the temp roots, sorted.
scratch_dirs() {
	local r d
	for r in /tmp "${TMPDIR:-/tmp}"; do
		r=$(cd "$r" 2>/dev/null && pwd -P) || continue
		for d in "$r"/e-??????; do [ ! -d "$d" ] || printf '%s\n' "$d"; done
	done | LC_ALL=C sort -u
}
scratch_before=$(scratch_dirs)
echo "Evals: $dir ($what, model ${KIT_EVAL_MODEL:-sonnet}, judge ${KIT_EVAL_JUDGE_MODEL:-sonnet}, ${KIT_EVAL_RUNS:-3} runs per case, ceiling \$${KIT_EVAL_MAX_USD:-12})" >&2
# Flags after --, on a line of their own (the header comment says why).
[ "$extra_flags" -eq 0 ] || echo "ℹ run-evals: flags after --: $*" >&2
"$claude_bin" plugin eval "$dir" \
	--scaffold --trust-plugin --no-publish --ablation none \
	--model "${KIT_EVAL_MODEL:-sonnet}" --judge-model "${KIT_EVAL_JUDGE_MODEL:-sonnet}" --runs "${KIT_EVAL_RUNS:-3}" --concurrency 4 \
	--max-cost-usd "${KIT_EVAL_MAX_USD:-12}" --keep-temp \
	--output-dir "$out" --json "$out/result.json" ${tag_args[@]+"${tag_args[@]}"} "$@" </dev/null >"$out/eval.log" 2>&1
rc=$?

# strays: scratch directories that appeared during this run and are still there (a run
# the result doesn't name: the CLI stopped early, or wrote no result). They aren't
# removed: another eval run going on now would look the same. Named, with the command.
strays() {
	local now new=""
	now=$(scratch_dirs)
	new=$(comm -13 <(printf '%s\n' "$scratch_before") <(printf '%s\n' "$now") | tr '\n' ' ')
	[ -z "${new// /}" ] || echo "⚠ run-evals: scratch directories that appeared during this run and remain (this run's, unless another eval is running): $new. Each is write-protected: chmod -R u+rwx <dir> && rm -rf <dir>" >&2
}
if [ ! -s "$out/result.json" ]; then
	strays
	cat "$out/eval.log" >&2
	echo "✘ run-evals: no result was written (claude plugin eval exit $rc); log: $out/eval.log" >&2
	exit 2
fi
# Keep the trace of each run that failed, then remove the runs' scratch directories
# (kept by --keep-temp so there was something to copy). Only a directory shaped like
# the CLI's is removed: named e- plus six characters, directly under a temp root (/tmp,
# /private/tmp, or $TMPDIR), with the trace at out/trace.jsonl inside it. Anything else
# the result names is left alone and listed. A failed run's directory is removed only
# once its trace is safely copied.
caller_keeps=0
for arg in "$@"; do [ "$arg" != --keep-temp ] || caller_keeps=1; done
traces=$out/failed-traces
kept=0 left="" lost=""
if ! jq -r '.cases[] | .name as $c | (.arms // {}) | to_entries[] | .key as $a | (.value // []) | to_entries[]
	| [(.value.passed == true and (.value.error == null)), ($c | gsub("[^A-Za-z0-9._-]"; "_")), $a, (.key + 1), (.value.tracePath // "-")] | @tsv' \
	"$out/result.json" >"$out/runs.tsv" 2>"$out/runs.err"; then
	echo "⚠ run-evals: couldn't list the runs in $out/result.json ($(head -1 "$out/runs.err")): no trace was copied and no scratch directory removed" >&2
	: >"$out/runs.tsv"
fi
while IFS=$(printf '\t') read -r passed case_name arm n trace; do
	copied=1
	if [ "$passed" != true ]; then
		if [ -f "$trace" ] && mkdir -p "$traces" && cp "$trace" "$traces/$case_name-$arm-$n.jsonl"; then
			kept=$((kept + 1))
		else
			copied=0; lost="$lost $case_name-$arm-$n"
		fi
	fi
	[ "$trace" != - ] || continue
	[ "$caller_keeps" -eq 0 ] || continue
	scratch=$(dirname "$(dirname "$trace")")
	[ -d "$scratch" ] || continue
	parent=$(cd "$(dirname "$scratch")" 2>/dev/null && pwd -P) || parent=""
	ours=0
	case "$trace" in "$scratch/out/trace.jsonl") case "$(basename "$scratch")" in e-??????) ours=1 ;; esac ;; esac
	if [ "$ours" -eq 1 ]; then
		ours=0
		for tmp_root in /tmp /private/tmp "${TMPDIR:-/tmp}"; do
			[ "$parent" != "$(cd "$tmp_root" 2>/dev/null && pwd -P)" ] || ours=1
		done
	fi
	if [ "$ours" -eq 0 ] || [ "$copied" -eq 0 ]; then left="$left $scratch"; continue; fi
	# The CLI write-protects the directory and seals part of it (mode 000), so open it
	# up first: rm alone fails on both (seen on 2.1.332).
	chmod -R u+rwx "$scratch" 2>/dev/null
	rm -rf "$scratch" 2>/dev/null || left="$left $scratch"
done <"$out/runs.tsv"
rm -f "$out/runs.tsv" "$out/runs.err"
[ "$kept" -eq 0 ] || echo "ℹ run-evals: $kept failed run(s): each one's trace is in $traces (<case>-<arm>-<run>.jsonl)" >&2
[ -z "$lost" ] || echo "⚠ run-evals: no trace could be kept for:$lost (none was written, or it couldn't be copied to $traces)" >&2
[ -z "$left" ] || echo "⚠ run-evals: not removed (not a scratch directory this script recognises, one it couldn't delete, or one whose trace wasn't copied):$left" >&2
[ "$caller_keeps" -eq 0 ] || echo "ℹ run-evals: --keep-temp: every run's scratch directory is kept (the tracePath of each run in $out/result.json)" >&2
[ "$caller_keeps" -ne 0 ] || strays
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

# stamp: record that this suite passed on this content, or say why not.
stamp() {
	local id stamps
	[ "$extra_flags" -eq 0 ] || { echo "a narrowed run (flags after --)"; return 1; }
	[ "${KIT_EVAL_RUNS:-3}" -ge 3 ] 2>/dev/null || { echo "fewer than three runs per case"; return 1; }
	[ "${KIT_EVAL_MODEL:-sonnet}" = sonnet ] || { echo "not the default model (sonnet)"; return 1; }
	[ "${KIT_EVAL_JUDGE_MODEL:-sonnet}" = sonnet ] || { echo "not the default judge (sonnet)"; return 1; }
	[ "$(jq -r '.partial // false' "$out/result.json")" = false ] || { echo "a partial result"; return 1; }
	[ "$id_rc" -eq 0 ] || { echo "$id_before"; return 1; }
	id=$(own_content_id) || { echo "$id"; return 1; }
	[ "$id" = "$id_before" ] || { echo "the suite's files changed during the run"; return 1; }
	if ! { stamps=$(cd "$root" && eval_stamp_dir) && mkdir -p "$stamps" \
		&& printf '%s %s model=%s judge=%s runs=%s claude=%s\n' "$id" "$(date +%Y-%m-%d)" "${KIT_EVAL_MODEL:-sonnet}" "${KIT_EVAL_JUDGE_MODEL:-sonnet}" \
			"${KIT_EVAL_RUNS:-3}" "$(jq -r '.claudeVersion // "?"' "$out/result.json")" >>"$stamps/$suite"; }; then
		echo "couldn't write it"; return 1
	fi
	echo "✔ run-evals: stamped $suite (${id:0:12}): the pre-push hook won't ask for this run while that content is unchanged" >&2
}

case $rc in
	0) why=$(stamp) || echo "ℹ run-evals: no stamp written: ${why:-unknown reason}. The pre-push hook will still ask for a full run of this suite" >&2
	   exit 0 ;;
	1) exit 1 ;;
	*) echo "✘ run-evals: the suite didn't finish (claude plugin eval exit $rc); see $out/eval.log" >&2; exit 2 ;;
esac
