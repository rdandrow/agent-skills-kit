#!/usr/bin/env bash
# Cases for scripts/run-evals.sh, against a stub `claude`: the stub records its
# arguments and writes the result file it's told to, so no case here starts a real,
# billed eval run. Two things keep the real CLI out of reach, so one failing doesn't
# matter: KIT_EVAL_CLAUDE names the stub, and the script under test is a copy in a
# scratch kit root with no node_modules beside it, on a PATH whose first `claude` is
# the stub too. Targets are throwaway plugin and kit-root directories.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
mkdir -p "$T/kit/scripts/lib" "$T/stubbin"
kitroot=$(cd "$T/kit" && pwd)   # as the script spells its own root
cp "$KIT/scripts/run-evals.sh" "$kitroot/scripts/" || exit 2
cp "$KIT/scripts/lib/eval-stamp.sh" "$kitroot/scripts/lib/" || exit 2
export KIT_EVAL_STAMPS=$T/stamps   # never the real clone's stamps
evals=$kitroot/scripts/run-evals.sh
command -v jq >/dev/null || { if [ -n "${CI:-}" ]; then echo "  ✘ these cases need jq"; exit 2; fi; echo "  ⚠ skipped: these cases need jq"; exit 0; }

# The stub: STUB_RC is its exit code; STUB_RESULT, if set, is copied to the --json path.
cat >"$T/claude" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$STUB_ARGS"
out=""
while [ $# -gt 0 ]; do [ "$1" != --json ] || out=$2; shift; done
[ -z "${STUB_RESULT:-}" ] || cp "$STUB_RESULT" "$out"
[ -z "${STUB_EDITS:-}" ] || echo "edited during the run" >>"$STUB_EDITS"
[ -z "${STUB_STRAY:-}" ] || mkdir -p "$STUB_STRAY/out"
[ -z "${STUB_BLOCK:-}" ] || echo "a file where a directory should go" >"$STUB_BLOCK"
# STUB_INT: Ctrl-C reaches the whole process group; here, the script that started the
# run-evals.sh that started this stub (the --unstamped loop).
[ -z "${STUB_INT:-}" ] || kill -INT "$(ps -o ppid= -p "$PPID" | tr -d ' ')"
echo "stub: ran"
exit "${STUB_RC:-0}"
STUB
chmod +x "$T/claude"
cp "$T/claude" "$T/stubbin/claude"
export PATH=$T/stubbin:$PATH
[ "$(command -v claude)" = "$T/stubbin/claude" ] || { echo "  ✘ the stub isn't the first claude on PATH"; exit 2; }
export KIT_EVAL_CLAUDE=$T/claude STUB_ARGS=$T/args KIT_EVAL_OUT=$T/out
unset KIT_EVAL_MODEL KIT_EVAL_JUDGE_MODEL KIT_EVAL_RUNS KIT_EVAL_MAX_USD

cat >"$T/pass.json" <<'JSON'
{"cases": [{"name": "alpha-case", "aggregates": {"score": 1}, "arms": {"with": [{"graders": [{"name": "fired", "passed": true}]}]}}],
 "aggregates": {"casesPassed": 1, "casesTotal": 1}, "costUsd": 0.123, "claudeVersion": "9.9.9"}
JSON
cat >"$T/fail.json" <<'JSON'
{"cases": [{"name": "alpha-case", "aggregates": {"score": 1}, "arms": {"with": [{"graders": [{"name": "fired", "passed": true}]}]}},
           {"name": "beta-case", "aggregates": {"score": 0.333}, "arms": {"with": [
             {"graders": [{"name": "waits", "passed": false, "explanation": "it pushed"}, {"name": "indicator", "passed": false, "scored": false}]},
             {"graders": [{"name": "waits", "passed": false, "explanation": "it pushed"}]},
             {"error": "ran out of turns", "graders": []}]}}],
 "aggregates": {"casesPassed": 1, "casesTotal": 2}, "costUsd": 0.5, "claudeVersion": "9.9.9"}
JSON
cat >"$T/none.json" <<'JSON'
{"cases": [], "aggregates": {"casesPassed": 0, "casesTotal": 0}, "costUsd": 0, "claudeVersion": "9.9.9"}
JSON

# A throwaway plugin with a suite, and a throwaway kit root with a cross-plugin suite.
plugin=$T/a-plugin
mkdir -p "$plugin/.claude-plugin" "$plugin/evals/one"
echo '{"name": "a-plugin", "version": "1.0.0"}' >"$plugin/.claude-plugin/plugin.json"
# The scratch kit root the script copy sits in: a plugin called kit-dev (the default
# target), and a cross-plugin suite.
root=$kitroot
mkdir -p "$root/plugins/kit-dev/.claude-plugin" "$root/plugins/kit-dev/evals/one" "$root/plugins/p1" "$root/evals/tagged" "$root/evals/other"
echo '{"name": "kit-dev", "version": "1.0.0"}' >"$root/plugins/kit-dev/.claude-plugin/plugin.json"
tagged() { printf -- '---\ndescription: x\ntags: [%s]\nplugins: ["../../plugins/p1"]\n---\n\n%s\n' "$1" "${2:-A request.}"; }
tagged "cross-plugin, trigger" >"$root/evals/tagged/prompt.md"
tagged "trigger, cross-plugin" >"$root/evals/other/prompt.md"
args() { cat "$STUB_ARGS"; }
run() { rm -f "$STUB_ARGS"; "$evals" "$@"; }
ran() { [ -e "$STUB_ARGS" ] && echo "the CLI ran" || echo "the CLI never ran"; }

# --- targets --------------------------------------------------------------------------------
export STUB_RESULT=$T/pass.json STUB_RC=0
t  "a plugin directory: its suite runs"                0 "Evals: $plugin \\(plugin, model sonnet, judge sonnet, 3 runs per case" run "$plugin"
t  "…the CLI gets that directory"                      0 "^plugin eval $plugin --scaffold --trust-plugin --no-publish --ablation none " args
tn "…and no tag filter"                                0 '--tag'                args
t  "…and each run's scratch directory is kept, for its trace" 0 ' --keep-temp --output-dir ' args
t  "flags after -- are printed under the header, for a log quoted later" 0 '^ℹ run-evals: flags after --: --case one --runs 2$' run "$plugin" -- --case one --runs 2
tn "…and a run with no flags after -- prints no flags line" 0 'flags after --'    run "$plugin"
t  "a kit root: its cross-plugin suite runs"           0 "Evals: $root \\(cross-plugin suite," run "$root"
t  "…the CLI gets the root"                            0 "^plugin eval $root "   args
t  "…and only the cases tagged cross-plugin"           0 ' --tag cross-plugin( |$)' args
t  "the run says when KIT_EVAL_CLAUDE replaces the CLI" 0 "run-evals: running $T/claude \(KIT_EVAL_CLAUDE\), not the pinned claude CLI" run "$plugin"
t  "a trailing slash on the target is dropped"         0 "Evals: $root \\(cross-plugin suite," run "$root/"
t  "no argument: kit-dev's suite"                      0 "Evals: $root/plugins/kit-dev \\(plugin," run
t  "a plugin by name"                                  0 "Evals: $root/plugins/kit-dev \\(plugin," run kit-dev
t  "cross-plugin: the suite at the root the script is in" 0 "Evals: $root \\(cross-plugin suite," run cross-plugin
# The repo's own cross-plugin cases, as a directory target: fails if one loses its tag.
t  "the repo's own cross-plugin suite: every case tagged" 0 "Evals: $KIT \\(cross-plugin suite," run "$KIT"
no_override() { env -u KIT_EVAL_CLAUDE "$evals" "$plugin"; }
t  "without the override, the claude on PATH runs (here, the stub)" 0 '^✔ alpha-case  1$' no_override
tn "…and nothing says an override is in use"           0 'KIT_EVAL_CLAUDE'      no_override
t  "flags after -- reach the CLI"                      0 " --case alpha-\\* --runs 1$" sh -c "'$evals' '$plugin' -- --case 'alpha-*' --runs 1 >/dev/null 2>&1; cat '$STUB_ARGS'"
models() { KIT_EVAL_MODEL=opus KIT_EVAL_JUDGE_MODEL=haiku KIT_EVAL_RUNS=5 KIT_EVAL_MAX_USD=2 run "$plugin" >/dev/null 2>&1; args; }
t  "the model, judge, runs, and ceiling come from the environment" 0 ' --model opus --judge-model haiku --runs 5 --concurrency 4 --max-cost-usd 2 ' models
default_judge() { run "$plugin" >/dev/null 2>&1; args; }
t  "…and the judge isn't left to the CLI's default"     0 ' --model sonnet --judge-model sonnet --runs 3 ' default_judge
t  "…and the ceiling is 12, above kit-dev's suite"     0 ' --max-cost-usd 12 ' default_judge
t  "…and the banner says that ceiling"                 0 'runs per case, ceiling [$]12\)' run "$plugin"

# --- targets it refuses, before any run ------------------------------------------------------
mkdir -p "$T/neither/evals"
t  "a directory that's neither a plugin nor a kit root" 2 "$T/neither is neither a plugin \\(no \\.claude-plugin/plugin\\.json\\) nor a kit root \\(no plugins/\\)" run "$T/neither"
t  "…never reaches the CLI"                            0 '^the CLI never ran$'   ran
mkdir -p "$T/no-evals/.claude-plugin"; echo '{}' >"$T/no-evals/.claude-plugin/plugin.json"
t  "a plugin with no evals directory"                  2 "$T/no-evals has no evals/ directory" run "$T/no-evals"
t  "an unknown plugin name"                            2 "plugins/nope is neither a plugin" run nope
mkdir -p "$root/evals/untagged"
tagged "trigger" "tags: [cross-plugin] is a line of this prompt's body, not its frontmatter." >"$root/evals/untagged/prompt.md"
t  "a cross-plugin case without the tag stops the run" 2 'no cross-plugin tag in: evals/untagged\. This run takes only cases with it' run "$root"
t  "…before the CLI starts"                            0 '^the CLI never ran$'   ran
tagged "cross-plugin-ish, trigger" >"$root/evals/untagged/prompt.md"
t  "a tag that only starts with cross-plugin doesn't count" 2 'no cross-plugin tag in: evals/untagged\.' run "$root"
tagged "cross-plugin" >"$root/evals/untagged/prompt.md"
t  "the tag alone in the list counts"                  0 "Evals: $root \\(cross-plugin suite," run "$root"
tagged '"cross-plugin", "trigger"' >"$root/evals/untagged/prompt.md"
t  "quoted tags count too"                             0 "Evals: $root \\(cross-plugin suite," run "$root"
printf -- '---\ndescription: x\ntags:\n  - cross-plugin\n---\n\nA request.\n' >"$root/evals/untagged/prompt.md"
t  "a block list isn't read: refused, with the form to write" 2 'each case needs a prompt\.md with "tags: \[cross-plugin, …\]" on one line' run "$root"
rm -r "$root/evals/untagged"
# Cases the CLI would find that a look at evals/*/prompt.md alone would miss.
mkdir -p "$root/evals/group/nested"
tagged "trigger" >"$root/evals/group/nested/prompt.md"
t  "a nested case without the tag stops the run too"   2 'no cross-plugin tag in: evals/group/nested\.' run "$root"
rm -r "$root/evals/group"
mkdir -p "$root/evals/yaml-only"
printf 'schema_version: "1.1"\nname: yaml-only\ntags: [cross-plugin]\n' >"$root/evals/yaml-only/case.yaml"
t  "a case with only a case.yaml is refused: the tag is read from prompt.md" 2 'no cross-plugin tag in: evals/yaml-only\.' run "$root"
rm -r "$root/evals/yaml-only"
mkdir -p "$root/evals/results/2026/old-run"
tagged "trigger" >"$root/evals/results/2026/old-run/prompt.md"
t  "a results directory isn't a case"                  0 "Evals: $root \\(cross-plugin suite," run "$root"
rm -r "$root/evals/results"
# A caller's --tag would widen the run (the CLI takes a case with any of the tags).
t  "--tag with the cross-plugin suite is refused"      2 "no --tag with the cross-plugin suite \\(it would add cases, not narrow them\\): narrow with --case" run "$root" -- --tag work-step
t  "…before the CLI starts"                            0 '^the CLI never ran$'   ran
t  "…in its --tag=x form too"                          2 'no --tag with the cross-plugin suite' run "$root" -- --tag=work-step
t  "…but --case is fine there"                         0 " --tag cross-plugin --case tagged\$" sh -c "'$evals' '$root' -- --case tagged >/dev/null 2>&1; cat '$STUB_ARGS'"
t  "…and --tag still reaches a plugin's own suite"     0 " --tag work-step\$" sh -c "'$evals' '$plugin' -- --tag work-step >/dev/null 2>&1; cat '$STUB_ARGS'"
t  "a second argument that isn't --"                   2 'usage: run-evals\.sh' run "$plugin" --runs
no_cli() { KIT_EVAL_CLAUDE=$T/no-such-claude run "$plugin"; }
t  "a KIT_EVAL_CLAUDE that isn't a command"            2 "KIT_EVAL_CLAUDE isn't a command" no_cli

# --- reading the result -------------------------------------------------------------------------
t  "a passing case is listed with its score"           0 '^✔ alpha-case  1$'    run "$plugin"
# shellcheck disable=SC2016  # a literal $ in the pattern
t  "…and the summary: cases, cost, CLI version"        0 '1/1 cases passed, \$0\.12, claude 9\.9\.9\. Results and report: ' run "$plugin"
export STUB_RESULT=$T/fail.json STUB_RC=1
t  "a failing case fails the run, exit 1"              1 '^✘ beta-case  0\.33$'  run "$plugin"
t  "…with each failed grader, counted across runs"     1 '^      2x waits: it pushed$' run "$plugin"
t  "…and a run that errored"                           1 '^      run error: ran out of turns$' run "$plugin"
tn "…but not a grader that isn't part of the score"    1 'indicator'            run "$plugin"
t  "…the passing case is still listed"                 1 '^✔ alpha-case  1$'    run "$plugin"
export STUB_RESULT=$T/none.json STUB_RC=0
t  "no case ran: exit 1, whatever the CLI's exit"      1 'no case ran \(a --case or --tag filter that matches nothing\?\)' run "$plugin"
export STUB_RESULT=$T/pass.json STUB_RC=2
t  "the CLI stopped early: exit 2"                     2 "the suite didn't finish \\(claude plugin eval exit 2\\)" run "$plugin"
unset STUB_RESULT; export STUB_RC=0
t  "no result file: exit 2, with the CLI's own output" 2 'no result was written \(claude plugin eval exit 0\)' run "$plugin"
t  "…shown"                                            2 '^stub: ran$'          run "$plugin"
# An earlier run's result in the same output directory is never reported as this run's.
export STUB_RESULT=$T/pass.json; run "$plugin" >/dev/null 2>&1; unset STUB_RESULT
t  "an earlier run's result isn't reported again"      2 'no result was written' run "$plugin"

# --- a failed run's trace is kept, and the scratch directories go ------------------------------------
# The CLI, told --keep-temp, leaves one scratch directory per run (e- plus six
# characters, under a temp root) with out/trace.jsonl in it, and names each in the
# result. These cases make $T/tmp the temp root (TMPDIR) and build the directories as
# the CLI leaves them: write-protected, with a sealed part nobody can read.
# beta-case fails its second run and errors in its third; its fourth failed and wrote
# no trace. odd-case names paths that aren't scratch directories.
tmp=$T/tmp
open_up() { [ ! -d "$tmp" ] || chmod -R u+rwx "$tmp"; }
scratch() {
	local n
	open_up; rm -rf "$tmp"; mkdir -p "$tmp"
	for n in aaaaa1 bbbbb1 bbbbb2 bbbbb3; do
		mkdir -p "$tmp/e-$n/out" "$tmp/e-$n/home" "$tmp/e-$n/sealed/inner"; echo "trace of $n" >"$tmp/e-$n/out/trace.jsonl"
		chmod 000 "$tmp/e-$n/sealed"; chmod 500 "$tmp/e-$n"
	done
	mkdir -p "$tmp/other/out" "$tmp/e-cccccc/sub/out" "$tmp/deep/e-dddddd/out" "$tmp/e-eeeeee/logs"
	echo "another layout" >"$tmp/e-eeeeee/logs/trace.jsonl"
	echo "not ours" >"$tmp/other/out/trace.jsonl"; echo "nested" >"$tmp/e-cccccc/sub/out/trace.jsonl"; echo "not under a temp root" >"$tmp/deep/e-dddddd/out/trace.jsonl"
	jq -n --arg t "$(cd "$tmp" && pwd -P)" '{cases: [
		{name: "alpha-case", aggregates: {score: 1}, arms: {with: [{passed: true, graders: [], tracePath: ($t + "/e-aaaaa1/out/trace.jsonl")}]}},
		{name: "never-loaded", aggregates: {score: 0}},
		{name: "beta case/x", aggregates: {score: 0.33}, arms: {with: [
			{passed: true, graders: [], tracePath: ($t + "/e-bbbbb1/out/trace.jsonl")},
			{passed: false, graders: [{name: "waits", passed: false}], tracePath: ($t + "/e-bbbbb2/out/trace.jsonl")},
			{passed: true, error: "ran out of turns", graders: [], tracePath: ($t + "/e-bbbbb3/out/trace.jsonl")},
			{passed: false, graders: []}]}},
		{name: "odd-case", aggregates: {score: 1}, arms: {with: [
			{passed: true, graders: [], tracePath: ($t + "/other/out/trace.jsonl")},
			{passed: true, graders: [], tracePath: ($t + "/e-cccccc/sub/out/trace.jsonl")},
			{passed: true, graders: [], tracePath: ($t + "/deep/e-dddddd/out/trace.jsonl")},
			{passed: true, graders: [], tracePath: ($t + "/e-eeeeee/logs/trace.jsonl")}]}}],
		aggregates: {casesPassed: 2, casesTotal: 4}, costUsd: 0.4, claudeVersion: "9.9.9"}' >"$T/traces.json"
}
ptmp() { cd "$tmp" && pwd -P; }
traced() { scratch; TMPDIR=$tmp STUB_RESULT=$T/traces.json STUB_RC=1 run "$plugin" "$@"; }
names_in() { (cd "$1" && printf '%s ' *); }   # the entries of a directory, sorted, on one line
kept_traces() { traced >/dev/null 2>&1; names_in "$KIT_EVAL_OUT/failed-traces"; }
t  "a failed run's trace is copied into the results"  1 "2 failed run\\(s\\): each one.s trace is in $KIT_EVAL_OUT/failed-traces" traced
t  "…the failed run and the one that errored, named by case, arm, and run" 0 '^beta_case_x-with-2\.jsonl beta_case_x-with-3\.jsonl $' kept_traces
trace_text() { traced >/dev/null 2>&1; cat "$KIT_EVAL_OUT/failed-traces/beta_case_x-with-2.jsonl"; }
t  "…with that run's own trace in it"                 0 '^trace of bbbbb2$'    trace_text
t  "a failed run that wrote no trace is said"         1 'no trace could be kept for: beta_case_x-with-4 ' traced
left_behind() { traced "$@" >/dev/null 2>&1; names_in "$tmp"; }
t  "…and the runs' scratch directories are removed, a case with no runs and all" 0 '^deep e-cccccc e-eeeeee other $' left_behind
t  "a path that isn't a scratch directory's is left alone, and named" 1 "not removed \\(not a scratch directory this script recognises, one it couldn.t delete, or one whose trace wasn.t copied\\):.* $(ptmp)/other( |\$)" traced
t  "…so is a trace deeper inside a directory with the right name" 1 "not removed .*: .*$(ptmp)/e-cccccc/sub( |\$)" traced
t  "…a directory with the right name whose trace isn't at out/trace.jsonl" 1 "not removed .*: .*$(ptmp)/e-eeeeee( |\$)" traced
t  "…and a directory with the right name that isn't under a temp root" 1 "not removed .*: .*$(ptmp)/deep/e-dddddd( |\$)" traced
# A trace that can't be copied (a file sits where the traces directory goes): the
# directory holding the only copy stays.
uncopied() { scratch; rm -rf "$KIT_EVAL_OUT"; mkdir -p "$KIT_EVAL_OUT"; TMPDIR=$tmp STUB_RESULT=$T/traces.json STUB_RC=1 STUB_BLOCK=$KIT_EVAL_OUT/failed-traces run "$plugin" "$@" 2>&1; names_in "$tmp"; }
t  "a failed run whose trace can't be copied keeps its scratch directory" 0 '^deep e-bbbbb2 e-bbbbb3 e-cccccc e-eeeeee other $' sh -c "$(declare -f scratch open_up names_in run uncopied); tmp='$tmp' T='$T' KIT_EVAL_OUT='$KIT_EVAL_OUT' evals='$evals' plugin='$plugin' STUB_ARGS='$STUB_ARGS'; export KIT_EVAL_CLAUDE='$KIT_EVAL_CLAUDE' STUB_ARGS KIT_EVAL_OUT; uncopied | tail -1"
rm -rf "$KIT_EVAL_OUT"
# A scratch directory the script can't delete (its parent is read-only) is named, not passed over.
undeletable() { scratch; chmod 500 "$tmp"; TMPDIR=$tmp STUB_RESULT=$T/traces.json STUB_RC=1 run "$plugin"; local rc=$?; chmod 700 "$tmp"; return $rc; }
if [ "$(id -u)" != 0 ]; then t "a scratch directory that can't be deleted is named" 1 "not removed .*: .*$(mkdir -p "$tmp"; ptmp)/e-aaaaa1( |\$)" undeletable; fi
t  "the caller's own --keep-temp keeps every directory" 0 '^deep e-aaaaa1 e-bbbbb1 e-bbbbb2 e-bbbbb3 e-cccccc e-eeeeee other $' left_behind -- --keep-temp
t  "…and says so"                                     1 "--keep-temp: every run.s scratch directory is kept" traced -- --keep-temp
# A result this script can't list the runs of: said, and nothing is removed.
unlistable() { scratch; echo '{"cases": [{"name": "x", "aggregates": {"score": 1}, "arms": "not an object"}], "aggregates": {"casesPassed": 1, "casesTotal": 1}}' >"$T/odd.json"; TMPDIR=$tmp STUB_RESULT=$T/odd.json STUB_RC=0 run "$plugin"; }
t  "a result whose runs can't be listed: said, not passed over" 2 "couldn.t list the runs in .*: no trace was copied and no scratch directory removed" unlistable
# A run the result doesn't name (the CLI stopped early) leaves its directory: named, with the command.
stray() { scratch; TMPDIR=$tmp STUB_RESULT=$T/pass.json STUB_RC=0 STUB_STRAY=$tmp/e-zzzzzz run "$plugin"; }
t  "a scratch directory the result doesn't name is reported, with how to remove it" 0 "scratch directories that appeared during this run and remain .*: $(ptmp)/e-zzzzzz \\. Each is write-protected: chmod -R u\\+rwx <dir> && rm -rf <dir>" stray
tn "…one that was there before the run isn't"         0 'e-aaaaa1'             stray
no_result_stray() { scratch; env -u STUB_RESULT TMPDIR="$tmp" STUB_RC=0 STUB_STRAY="$tmp/e-zzzzzz" "$evals" "$plugin"; }
t  "…also when the run wrote no result"               2 "appeared during this run and remain .*: $(ptmp)/e-zzzzzz " no_result_stray
# A later run with no failures clears the earlier run's traces from the same results directory.
no_old_traces() { traced >/dev/null 2>&1; STUB_RESULT=$T/pass.json STUB_RC=0 run "$plugin" >/dev/null 2>&1; [ -e "$KIT_EVAL_OUT/failed-traces" ] && echo "still there" || echo "gone"; }
t  "a passing run leaves no traces from an earlier one" 0 '^gone$'             no_old_traces
# …and so does a run that writes no result at all.
no_result_traces() { traced >/dev/null 2>&1; env -u STUB_RESULT STUB_RC=0 "$evals" "$plugin" >/dev/null 2>&1; [ -e "$KIT_EVAL_OUT/failed-traces" ] && echo "still there" || echo "gone"; }
t  "…nor does a run that writes no result"            0 '^gone$'               no_result_traces
export STUB_RESULT=$T/pass.json STUB_RC=0
tn "…and says nothing about failed runs"              0 'failed run'           run "$plugin"
open_up   # so the scratch directory itself can be removed on exit

# --- the stamp a passing run leaves ---------------------------------------------------------------
# A second scratch kit root, this one a git checkout: a stamp is for a checkout's own
# suites, named by content the pre-push hook can compute from a commit.
gk=$T/gkit
mkdir -p "$gk/scripts/lib" "$gk/plugins/kit-dev/.claude-plugin" "$gk/plugins/kit-dev/evals/one" "$gk/plugins/kit-dev/skills/a" "$gk/evals/pair"
gk=$(cd "$gk" && pwd)
cp "$KIT/scripts/run-evals.sh" "$gk/scripts/"; cp "$KIT/scripts/lib/eval-stamp.sh" "$gk/scripts/lib/"
echo '{"name": "kit-dev", "version": "1.0.0"}' >"$gk/plugins/kit-dev/.claude-plugin/plugin.json"
printf '## 1.0.0\n\n- First.\n' >"$gk/plugins/kit-dev/CHANGELOG.md"
printf -- '---\nname: a\ndescription: Does a thing. Use when asked.\n---\n\nBody.\n' >"$gk/plugins/kit-dev/skills/a/SKILL.md"
echo "A request." >"$gk/plugins/kit-dev/evals/one/prompt.md"
tagged "cross-plugin" >"$gk/evals/pair/prompt.md"
git init -q -b main "$gk" && git -C "$gk" add -A && git -C "$gk" commit -qm start || exit 2
grun() { rm -f "$STUB_ARGS"; "$gk/scripts/run-evals.sh" "$@"; }
# shellcheck source=scripts/lib/eval-stamp.sh
. "$KIT/scripts/lib/eval-stamp.sh"
stamp_id() { tail -1 "$KIT_EVAL_STAMPS/$1" | cut -d' ' -f1; }       # the newest stamp's id
head_id() { (cd "$gk" && eval_content_id HEAD "$1"); }              # the committed content's id
# stamp_is_head <suite>: "same" when the newest stamp is for what HEAD holds.
stamp_is_head() { [ -n "$(stamp_id "$1")" ] && [ "$(stamp_id "$1")" = "$(head_id "$1")" ] && echo same || echo differs; }
gcommit() { git -C "$gk" add -A && git -C "$gk" commit -qm "$1"; }
export STUB_RESULT=$T/pass.json STUB_RC=0
t  "a passing run of a checkout's own suite is stamped" 0 '^✔ run-evals: stamped kit-dev \([0-9a-f]{12}\): the pre-push hook won.t ask' grun kit-dev
stamp_line() { tail -1 "$KIT_EVAL_STAMPS/kit-dev"; }
t  "…one line: the id, the date, the model, the judge, the runs, the CLI" 0 '^[0-9a-f]{40} [0-9]{4}-[0-9]{2}-[0-9]{2} model=sonnet judge=sonnet runs=3 claude=9\.9\.9$' stamp_line
t  "…its id is the committed content's, as the hook computes it" 0 '^same$' stamp_is_head kit-dev
# A run before the commit: the working tree's content, uncommitted and untracked files included.
echo "More." >>"$gk/plugins/kit-dev/skills/a/SKILL.md"; echo "new" >"$gk/plugins/kit-dev/skills/a/extra.md"
t  "an uncommitted change gets a stamp of its own" 0 '^differs$' sh -c "'$gk/scripts/run-evals.sh' kit-dev >/dev/null 2>&1; [ \"\$(tail -1 '$KIT_EVAL_STAMPS/kit-dev' | cut -d' ' -f1)\" = \"\$(cd '$gk' && git rev-parse HEAD >/dev/null && . scripts/lib/eval-stamp.sh && eval_content_id HEAD kit-dev)\" ] && echo same || echo differs"
index_untouched() { git -C "$gk" status --short | sort | tr '\n' '|'; }
t  "…without touching the real index"              0 '^ M plugins/kit-dev/skills/a/SKILL\.md\|\?\? plugins/kit-dev/skills/a/extra\.md\|$' index_untouched
gcommit "the change the run covered"
t  "…and once committed, the commit has that id"   0 '^same$' stamp_is_head kit-dev
echo '{"name": "kit-dev", "version": "1.0.1"}' >"$gk/plugins/kit-dev/.claude-plugin/plugin.json"
printf '## 1.0.1\n\n- Second.\n' >"$gk/plugins/kit-dev/CHANGELOG.md"; gcommit "the bump, after the run"
t  "a later bump of plugin.json and the changelog keeps the stamp good" 0 '^same$' stamp_is_head kit-dev
echo "An eval file." >"$gk/plugins/kit-dev/evals/one/extra.md"; gcommit "a case changed"
t  "…a change to a case doesn't"                   0 '^differs$' stamp_is_head kit-dev
t  "the cross-plugin suite is stamped under its own name" 0 '^✔ run-evals: stamped cross-plugin \(' grun cross-plugin
t  "…for the committed content"                    0 '^same$' stamp_is_head cross-plugin
echo "Body, reworded." >>"$gk/plugins/kit-dev/skills/a/SKILL.md"; gcommit "a skill's body"
t  "…which a skill's body isn't part of"           0 '^same$' stamp_is_head cross-plugin
printf -- '---\nname: a\ndescription: Does another thing. Use when asked.\n---\n\nBody.\n' >"$gk/plugins/kit-dev/skills/a/SKILL.md"; gcommit "a description"
t  "…and a skill's description is"                 0 '^differs$' stamp_is_head cross-plugin
grun cross-plugin >/dev/null 2>&1
echo "Another request." >>"$gk/evals/pair/prompt.md"; gcommit "a cross-plugin case"
t  "…and so are the cross-plugin cases themselves" 0 '^differs$' stamp_is_head cross-plugin
# Runs that vouch for less than the whole suite, or for something else, leave no stamp.
stamps_now() { cat "$KIT_EVAL_STAMPS"/* | wc -l | tr -d ' '; }
before=$(stamps_now)
t  "a narrowed run isn't stamped, and says why"    0 'no stamp written: a narrowed run \(flags after --\)\. The pre-push hook will still ask' grun kit-dev -- --case 'one'
t  "…but --keep-temp narrows nothing: that run is stamped" 0 '^✔ run-evals: stamped kit-dev \(' grun kit-dev -- --keep-temp
before=$(stamps_now)
few() { KIT_EVAL_RUNS=1 grun kit-dev; }
t  "…nor one with fewer than three runs per case"  0 'no stamp written: fewer than three runs per case' few
cheap() { KIT_EVAL_MODEL=haiku grun kit-dev; }
t  "…nor one on another model than the default"    0 'no stamp written: not the default model \(sonnet\)' cheap
other_judge() { KIT_EVAL_JUDGE_MODEL=haiku grun kit-dev; }
t  "…nor one with another judge than the default"  0 'no stamp written: not the default judge \(sonnet\)' other_judge
jq '.partial = true' "$T/pass.json" >"$T/partial.json"
partial() { STUB_RESULT=$T/partial.json grun kit-dev; }
t  "…nor a partial result"                         0 'no stamp written: a partial result' partial
t  "…nor a copy of a plugin somewhere else"        0 "no stamp written: $plugin isn.t this checkout.s own suite" grun "$plugin"
t  "…nor a suite outside any git checkout"         0 "no stamp written: $kitroot isn.t a git checkout" run kit-dev
during() { STUB_EDITS=$gk/plugins/kit-dev/skills/a/SKILL.md grun kit-dev; }
t  "…nor a suite whose files changed during the run" 0 "no stamp written: the suite.s files changed during the run" during
git -C "$gk" checkout -q -- plugins
echo "a file, not a directory" >"$T/not-a-dir"
blocked() { KIT_EVAL_STAMPS=$T/not-a-dir/stamps grun kit-dev; }
t  "…and a stamp that can't be written is said"   0 "no stamp written: couldn.t write it" blocked
failing() { STUB_RESULT=$T/fail.json STUB_RC=1 grun kit-dev; }
tn "…nor a failing run"                            1 'stamped'            failing
t  "…none of those wrote one"                      0 "^$before\$"         stamps_now

# Without KIT_EVAL_STAMPS, stamps live in the clone's shared git dir: a run from a
# linked worktree leaves one the main checkout (and its pre-push hook) reads.
git -C "$gk" worktree add -q "$T/gk-linked" -b linked
linked_run() { env -u KIT_EVAL_STAMPS "$T/gk-linked/scripts/run-evals.sh" kit-dev; }
t  "a run from a linked worktree is stamped"       0 '^✔ run-evals: stamped kit-dev \(' linked_run
shared() { (cd "$gk" && unset KIT_EVAL_STAMPS && d=$(eval_stamp_dir) && echo "$d" && tail -1 "$d/kit-dev" | cut -d' ' -f1); }
t  "…in the shared git dir, where the main checkout looks" 0 "/gkit/\\.git/kit-eval-stamps\$" shared
t  "…with the id of the content both hold"         0 "^$(head_id kit-dev)\$" shared

# --- --unstamped: the suites the pre-push hook would warn about, in one go --------------------------
# $gk has no remote yet: nothing to compare with, so a suite counts when it has no stamp.
gun() { rm -f "$STUB_ARGS"; "$gk/scripts/run-evals.sh" --unstamped "$@"; }
gun_log() { rm -f "$STUB_ARGS"; "$gk/scripts/run-evals.sh" --unstamped >"$T/gun.last" 2>&1; local rc=$?; cat "$T/gun.last"; return $rc; }
rm -rf "$KIT_EVAL_STAMPS"
t  "--unstamped with no origin: every suite with no run on record, and it says why" 0 "^Changed \\(couldn't find where this branch left the default branch of origin \\(none here, or a shallow clone or unrelated history\\), so every suite with no run on record counts\\), with no passing run on record: kit-dev cross-plugin\$" gun --dry-run
t  "…but a real run with no origin refuses: too wide a guess to bill" 2 '^✘ run-evals: couldn.t find where this branch left the default branch of origin \(none here, or a shallow clone or unrelated history\), so it can.t say what this branch changed, and nothing ran' gun
t  "…before the CLI starts"                         0 '^the CLI never ran$' ran
# An origin whose main shares no history with this branch (as a shallow clone has
# none to find): the same wording, and the same refusal.
git init -q -b main "$T/unrelated" && git -C "$T/unrelated" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m "unrelated" \
	&& git -C "$gk" remote add origin "$T/unrelated" && git -C "$gk" fetch -q origin 2>/dev/null || exit 2
t  "no merge base with origin's main: listed, and it says why" 0 "^Changed \\(couldn't find where this branch left the default branch of origin \\(none here, or a shallow clone or unrelated history\\), so every suite" gun --dry-run
t  "…and a real run refuses"                        2 '^✘ run-evals: couldn.t find where this branch left the default branch of origin' gun
t  "…before the CLI starts"                         0 '^the CLI never ran$' ran
git -C "$gk" remote remove origin || exit 2
git init -q --bare "$T/gk-origin.git" && git -C "$gk" remote add origin "$T/gk-origin.git" && git -C "$gk" push -q origin main 2>/dev/null || exit 2
t  "a branch that changed no suite: nothing to run, exit 0" 0 "^✔ run-evals: nothing to run: every suite is unchanged since this branch left origin.s default branch \\([0-9a-f]{7}\\), or has a passing run" gun
t  "…and the CLI never starts"                     0 '^the CLI never ran$' ran
git -C "$gk" switch -q -c feature
echo "A new line." >>"$gk/plugins/kit-dev/skills/a/extra.md"   # uncommitted: the working tree counts
t  "--dry-run lists the suites the branch changed"  0 '^  would run: scripts/run-evals\.sh kit-dev$' gun --dry-run
tn "…not one it didn't change"                      0 'run-evals\.sh cross-plugin' gun --dry-run
t  "…and runs nothing"                              0 '^the CLI never ran$' ran
t  "…saying so"                                     0 '^\(dry run: nothing ran, and nothing was billed\)$' gun --dry-run
t  "flags after --unstamped are refused: a narrowed run leaves no stamp" 2 'run-evals: --unstamped takes only --dry-run after it' gun -- --runs 1
t  "…before the CLI starts"                         0 '^the CLI never ran$' ran
export KIT_EVAL_OUT=$T/unstamped-out
t  "--unstamped runs the changed suite: its pass line and cost" 0 '^  ✔ kit-dev: 1/1 cases passed, [$]0\.12$' gun
t  "…its results in a directory of its own"         0 'aggregates' cat "$KIT_EVAL_OUT/kit-dev/result.json"
t  "…the CLI got that suite, whole"                 0 "^plugin eval $gk/plugins/kit-dev .* --json $KIT_EVAL_OUT/kit-dev/result\\.json\$" args
t  "…and it's stamped, so the next call has nothing to run" 0 '^✔ run-evals: nothing to run' gun
printf -- '---\nname: a\ndescription: Does a third thing. Use when asked.\n---\n\nBody.\n' >"$gk/plugins/kit-dev/skills/a/SKILL.md"
t  "a changed description: both suites run, with a total" 0 '^  total: [$]0\.24$' gun_log
t  "…the second one listed too"                     0 '^  ✔ cross-plugin: 1/1 cases passed, [$]0\.12$' cat "$T/gun.last"
echo "Again." >>"$gk/plugins/kit-dev/skills/a/extra.md"
failing_all() { STUB_RESULT=$T/fail.json STUB_RC=1 gun_log; }
t  "a failing suite: exit 1, marked in the summary" 1 '^  ✘ kit-dev: 1/2 cases passed, [$]0\.50$' failing_all
t  "…and still owed"                                0 '^  still with no passing run on record: kit-dev$' cat "$T/gun.last"
cheap_all() { KIT_EVAL_MODEL=haiku gun_log; }
t  "a passing run that leaves no stamp is still owed" 0 '^  still with no passing run on record: kit-dev$' cheap_all
no_result_all() { env -u STUB_RESULT "$gk/scripts/run-evals.sh" --unstamped; }
t  "a suite that writes no result: exit 2, and said" 2 "^  ✘ kit-dev: didn.t finish \\(exit 2\\), [$]0\\.00 spent\$" no_result_all
t  "all passing: every suite has its run"           0 '^  every suite now has a passing run on record for its content$' gun
# Two suites owed, and the first doesn't finish: the second, a billed run, isn't started.
printf -- '---\nname: a\ndescription: Does a fourth thing. Use when asked.\n---\n\nBody.\n' >"$gk/plugins/kit-dev/skills/a/SKILL.md"
cut_short() { STUB_RC=2 gun_log; }
t  "a suite cut short (exit 2, with a result): what it spent is in the total" 2 '^  total: [$]0\.12$' cut_short
t  "…its line says it didn't finish, and what it spent" 0 "^  ✘ kit-dev: didn.t finish \\(exit 2\\), [$]0\\.12 spent\$" cat "$T/gun.last"
t  "…and the suite after it isn't started"          0 '^  not started, after a suite that didn.t finish: cross-plugin$' cat "$T/gun.last"
tn "…no run of it at all"                           0 'Evals: .*cross-plugin suite' cat "$T/gun.last"
# run.sh starts each test file in the background, where SIGINT is ignored, and a shell
# can't trap a signal that was ignored when it started: perl puts the default back
# for the script under test.
if command -v perl >/dev/null; then
	interrupt() { rm -f "$STUB_ARGS"; STUB_INT=1 perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV' "$gk/scripts/run-evals.sh" --unstamped >"$T/gun.last" 2>&1; local rc=$?; cat "$T/gun.last"; return $rc; }
	t  "Ctrl-C during a suite: exit 130, and it says so" 130 '^  ✘ interrupted: no further suite was started$' interrupt
	t  "…the suite that ran is still in the summary, with its cost" 0 '^  ✔ kit-dev: 1/1 cases passed, [$]0\.12$' cat "$T/gun.last"
	t  "…and the next one was never started, with no other cause given" 0 '^  not started: cross-plugin$' cat "$T/gun.last"
	tn "…not run at all"                                0 'Evals: .*cross-plugin suite' cat "$T/gun.last"
elif [ -n "${CI:-}" ]; then
	echo "  ✘ the Ctrl-C cases need perl"; exit 2
else
	echo "  ⚠ the Ctrl-C cases are skipped: perl isn't installed"
fi
echo "Once more." >>"$gk/plugins/kit-dev/skills/a/extra.md"   # owed again, whichever way that went
# An earlier run's result in a reused KIT_EVAL_OUT isn't this run's cost.
stale_cost() { cp "$T/pass.json" "$KIT_EVAL_OUT/kit-dev/result.json"; KIT_EVAL_CLAUDE=$T/no-such-cli "$gk/scripts/run-evals.sh" --unstamped; }
t  "a suite that never started spent nothing, whatever an earlier result says" 2 "^  ✘ kit-dev: didn.t finish \\(exit 2\\), [$]0\\.00 spent\$" stale_cost
# A relative KIT_EVAL_OUT is the caller's directory, as in a plain run.
mkdir -p "$T/elsewhere"
relative() { (cd "$T/elsewhere" && KIT_EVAL_OUT=rel "$gk/scripts/run-evals.sh" --unstamped >/dev/null 2>&1; ls rel); }
t  "a relative KIT_EVAL_OUT is taken from where the command ran" 0 '^kit-dev$' relative
# The remote the branch is pushed to decides the comparison, as it does for the hook.
git init -q --bare "$T/gk-fork.git" && git -C "$gk" remote add fork "$T/gk-fork.git" && git -C "$gk" push -q fork main~1:refs/heads/main 2>/dev/null && git -C "$gk" fetch -q fork || exit 2
git -C "$gk" stash -q && git -C "$gk" switch -q -c off-main main || exit 2
t  "a branch at origin's main changed nothing against origin" 0 '^✔ run-evals: nothing to run: every suite is unchanged since this branch left origin.s default branch' gun --dry-run
git -C "$gk" config branch.off-main.pushRemote fork
t  "…pushed to a remote whose main is behind, it is compared with that one" 0 "^Changed since this branch left fork.s default branch \\([0-9a-f]{7}\\), with no passing run on record:" gun --dry-run
git -C "$gk" config --unset branch.off-main.pushRemote
git -C "$gk" config remote.pushDefault fork
t  "…so it is with remote.pushDefault"              0 "^Changed since this branch left fork.s default branch " gun --dry-run
git -C "$gk" config --unset remote.pushDefault
git -C "$gk" config branch.off-main.remote fork; git -C "$gk" config branch.off-main.merge refs/heads/main
t  "…and with the branch's own remote"              0 "^Changed since this branch left fork.s default branch " gun --dry-run
git -C "$gk" remote add never "$T/gk-fork.git"; git -C "$gk" config branch.off-main.pushRemote never
t  "…a remote never fetched is compared with origin's, and named as origin" 0 "unchanged since this branch left origin.s default branch" gun --dry-run
git -C "$gk" remote remove never
git -C "$gk" switch -q feature && git -C "$gk" branch -q -D off-main && git -C "$gk" stash pop -q || exit 2
# A suite whose content can't be read is an error, not a suite with nothing to run.
cp "$gk/scripts/lib/eval-stamp.sh" "$T/eval-stamp.good"
printf 'eval_content_id() { return 1; }\n' >>"$gk/scripts/lib/eval-stamp.sh"
t  "a suite whose content can't be read stops it: exit 2" 2 "^✘ run-evals: couldn.t read suite kit-dev\$" gun
t  "…before the CLI starts"                         0 '^the CLI never ran$' ran
cp "$T/eval-stamp.good" "$gk/scripts/lib/eval-stamp.sh"
t  "outside a git checkout it can't tell what changed" 2 "run-evals: --unstamped needs a git checkout" "$evals" --unstamped
git -C "$gk" checkout -q -- plugins; git -C "$gk" switch -q main

done_testing
