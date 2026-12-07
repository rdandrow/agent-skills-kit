#!/usr/bin/env bash
# Cases for scripts/run-evals.sh, against a stub `claude`: the stub records its
# arguments and writes the result file it's told to, so no case here starts a real,
# billed eval run. Two things keep the real CLI out of reach, so one failing doesn't
# matter: KIT_EVAL_CLAUDE names the stub, and the script under test is a copy in a
# scratch kit root with no node_modules beside it, on a PATH whose first `claude` is
# the stub too. Targets are throwaway plugin and kit-root directories.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
mkdir -p "$T/kit/scripts" "$T/stubbin"
kitroot=$(cd "$T/kit" && pwd)   # as the script spells its own root
cp "$KIT/scripts/run-evals.sh" "$kitroot/scripts/" || exit 2
evals=$kitroot/scripts/run-evals.sh
command -v jq >/dev/null || { if [ -n "${CI:-}" ]; then echo "  ✘ these cases need jq"; exit 2; fi; echo "  ⚠ skipped: these cases need jq"; exit 0; }

# The stub: STUB_RC is its exit code; STUB_RESULT, if set, is copied to the --json path.
cat >"$T/claude" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$STUB_ARGS"
out=""
while [ $# -gt 0 ]; do [ "$1" != --json ] || out=$2; shift; done
[ -z "${STUB_RESULT:-}" ] || cp "$STUB_RESULT" "$out"
echo "stub: ran"
exit "${STUB_RC:-0}"
STUB
chmod +x "$T/claude"
cp "$T/claude" "$T/stubbin/claude"
export PATH=$T/stubbin:$PATH
[ "$(command -v claude)" = "$T/stubbin/claude" ] || { echo "  ✘ the stub isn't the first claude on PATH"; exit 2; }
export KIT_EVAL_CLAUDE=$T/claude STUB_ARGS=$T/args KIT_EVAL_OUT=$T/out
unset KIT_EVAL_MODEL KIT_EVAL_RUNS KIT_EVAL_MAX_USD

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
t  "a plugin directory: its suite runs"                0 "Evals: $plugin \\(plugin, model sonnet, 3 runs per case" run "$plugin"
t  "…the CLI gets that directory"                      0 "^plugin eval $plugin --scaffold --trust-plugin --no-publish --ablation none " args
tn "…and no tag filter"                                0 '--tag'                args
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
models() { KIT_EVAL_MODEL=opus KIT_EVAL_RUNS=5 KIT_EVAL_MAX_USD=2 run "$plugin" >/dev/null 2>&1; args; }
t  "the model, runs, and ceiling come from the environment" 0 ' --model opus --runs 5 --concurrency 4 --max-cost-usd 2 ' models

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

done_testing
