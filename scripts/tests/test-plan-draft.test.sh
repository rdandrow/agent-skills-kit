#!/usr/bin/env bash
# Cases for scripts/test-plan-draft.sh, against made-up logs in the shapes check.sh,
# prove.sh (mutate.sh's table), and run-evals.sh print. The script reads only the
# files it's given, so nothing here touches the repo.
# shellcheck disable=SC2016  # the backticks and dollar signs in the logs and patterns are literal
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
draft=$KIT/scripts/test-plan-draft.sh
d=$T/logs
mkdir -p "$d"
p=/var/tmp/kit-prove-logs.x/mutate.y

# --- check.sh -------------------------------------------------------------------------
cat >"$d/check-pass.log" <<'EOF'
⚠ .claude/skills/x/SKILL.md is 254 lines (rule 6: keep it under ~250)
✔ description budgets: kit-dev 10/20
✔ script tests: 1400 cases
✔ kit checks passed
EOF
cat >"$d/check-fail.log" <<'EOF'
✔ description budgets: kit-dev 10/20
✘ plugins/kit-dev/skills/a/SKILL.md: version not bumped
EOF
cat >"$d/check-fast.log" <<'EOF'
ℹ script tests skipped (--fast): the full check runs them, at the push at the latest
✔ kit checks passed (--fast: without the script tests)
EOF
cat >"$d/check-skipped.log" <<'EOF'
ℹ script tests skipped (KIT_SKIP_SCRIPT_TESTS is set)
✔ kit checks passed
EOF
printf '✔ kit checks passed\n' >"$d/check-cut.log"
printf '⚠ jq not found: skipping the script tests\n✔ kit checks passed\n' >"$d/check-nojq.log"
printf '✔ script tests: 300 cases (only: check)\n✔ kit checks passed\n' >"$d/check-only.log"
printf '✔ script tests: 10 cases\n✔ kit checks passed (--fast: without the script tests)\n' >"$d/check-fast-only.log"
printf '✘ shellcheck found problems (above)\n✔ script tests: 10 cases\n✔ kit checks passed\n' >"$d/check-both.log"
printf 'hello\nworld\n' >"$d/other.log"

t  "check: a passing log gives its script-test cases"        0 '^\*\*`scripts/check\.sh`\*\*: passed, 1400 script-test cases$' "$draft" --check "$d/check-pass.log"
t  "check: …and every warning, as a line of its own"         0 '^- ⚠ \.claude/skills/x/SKILL\.md is 254 lines' "$draft" --check "$d/check-pass.log"
t  "check: a failing log is marked failed, exit 1"           1 '^\*\*`scripts/check\.sh`\*\*: ✘ failed$' "$draft" --check "$d/check-fail.log"
t  "check: …with each failure listed"                        1 '^- ✘ plugins/kit-dev/skills/a/SKILL\.md: version not bumped$' "$draft" --check "$d/check-fail.log"
t  "check: a --fast run isn't the check a test plan records" 1 'check\.sh`\*\*: ✘ passed without the script tests' "$draft" --check "$d/check-fast.log"
t  "check: …marked by its pass line alone, with no skipped line" 1 'check\.sh`\*\*: ✘ passed without the script tests' "$draft" --check "$d/check-fast-only.log"
t  "check: a log with a pass and a ✘ line (two runs in one file) isn't a pass" 1 '^- ✘ shellcheck found problems' "$draft" --check "$d/check-both.log"
t  "check: …nor one narrowed to some script tests (KIT_TESTS_ONLY)" 1 'check\.sh`\*\*: ✘ passed with only some script tests \(KIT_TESTS_ONLY=check\)' "$draft" --check "$d/check-only.log"
t  "check: …nor one that skipped them for want of jq"       1 'check\.sh`\*\*: ✘ passed without the script tests' "$draft" --check "$d/check-nojq.log"
t  "check: …nor one whose script tests were skipped"         1 'check\.sh`\*\*: ✘ passed without the script tests' "$draft" --check "$d/check-skipped.log"
t  "check: a pass with no case count is a cut-off log: refused" 2 "✘ test-plan-draft: $d/check-cut\\.log doesn't read as scripts/check\\.sh output" "$draft" --check "$d/check-cut.log"
t  "check: a log that isn't check.sh's is refused"           2 "doesn't read as scripts/check\\.sh output" "$draft" --check "$d/other.log"
tn "check: …and nothing is printed for it"                   2 '\*\*'                    "$draft" --check "$d/other.log"

# --- prove.sh ---------------------------------------------------------------------------
row() { printf '| %s | `scripts/a.sh` | `x%s` → `y` | %s | %s/run-%s.log |\n' "$1" "$1" "$2" "$p" "$1"; }
prove_head() { printf 'Copy: /var/tmp/kit-prove.z\n| # | File | Mutation | Result | Log |\n|---|---|---|---|---|\nSummary (TSV): %s/summary.tsv\n' "$p"; }
prove_end() { echo "Logs: $p (delete it when you're done)"; }
{ prove_head; row 1 killed; row 2 killed; prove_end; } >"$d/prove-pass.log"
{ prove_head; row 1 killed; row 2 SURVIVED; prove_end; } >"$d/prove-surv.log"
{ prove_head; row 1 'killed?'; prove_end; } >"$d/prove-doubt.log"
{ prove_head; row 1 killed; row 2 'timed out'; prove_end; } >"$d/prove-timeout.log"
{ prove_head; row 1 killed; row 2 killed; } >"$d/prove-cut.log"
{ cat "$d/prove-pass.log" "$d/prove-cut.log"; } >"$d/prove-then-cut.log"
{ prove_head; for i in $(seq 1 21); do if [ "$i" = 7 ]; then row "$i" SURVIVED; else row "$i" killed; fi; done; prove_end; } >"$d/prove-long.log"
{ prove_head; for i in $(seq 1 21); do row "$i" killed; done; prove_end; } >"$d/prove-long-pass.log"
printf 'Copy: /var/tmp/kit-prove.z\n✘ line 2: old text not found in scripts/a.sh\nspec rejected; nothing was changed\n' >"$d/prove-rejected.log"
{ prove_head; printf '| 1 | `scripts/a.sh` | `a \\| b` → `a` | killed | %s/run-0.log |\n' "$p"; prove_end; } >"$d/prove-pipe.log"

t  "prove: all killed gives the count, exit 0"               0 '^\*\*prove\.sh\*\*: 2 breaks: 2 killed$' "$draft" --prove "$d/prove-pass.log"
t  "prove: …and the table without the Log column"            0 '^\| 2 \| `scripts/a\.sh` \| `x2` → `y` \| killed \|$' "$draft" --prove "$d/prove-pass.log"
tn "prove: …no local log path in it"                         0 'run-[0-9]+\.log|kit-prove|Summary'     "$draft" --prove "$d/prove-pass.log"
t  "prove: a survivor is counted and marked, exit 1"         1 '^\*\*prove\.sh\*\*: ✘ 2 breaks: 1 killed, 1 SURVIVED$' "$draft" --prove "$d/prove-surv.log"
t  "prove: a timed-out break is not a kill, exit 1"         1 '^\*\*prove\.sh\*\*: ✘ 2 breaks: 1 killed, 1 timed out$' "$draft" --prove "$d/prove-timeout.log"
t  "prove: a killed? is not a kill, exit 1"                  1 '^\*\*prove\.sh\*\*: ✘ 1 break: 1 killed\?$' "$draft" --prove "$d/prove-doubt.log"
t  "prove: a long table is given whole: its survivor"       1 '^\| 7 \| `scripts/a\.sh` \| `x7` → `y` \| SURVIVED \|$' "$draft" --prove "$d/prove-long.log"
t  "prove: …and its last killed row, for the audit"         0 '^\| 21 \| `scripts/a\.sh` \| `x21` → `y` \| killed \|$' "$draft" --prove "$d/prove-long-pass.log"
t  "prove: a rejected spec has no breaks, and its error, exit 1" 1 '^\*\*prove\.sh\*\*: ✘ 0 breaks' "$draft" --prove "$d/prove-rejected.log"
t  "prove: …its error is listed"                             1 '^- ✘ line 2: old text not found in scripts/a\.sh$' "$draft" --prove "$d/prove-rejected.log"
t  "prove: an escaped pipe in a mutation stays in its cell"  0 '^\| 1 \| `scripts/a\.sh` \| `a \\\| b` → `a` \| killed \|$' "$draft" --prove "$d/prove-pipe.log"
t  "prove: a run cut off after some rows (no Logs line) is not a pass" 1 '^\*\*prove\.sh\*\*: ✘ 2 breaks: 2 killed$' "$draft" --prove "$d/prove-cut.log"
t  "prove: …and says it didn't finish"                        1 '^- ✘ the run did not finish' "$draft" --prove "$d/prove-cut.log"
t  "prove: …nor is a finished run followed by a cut-off one"   1 '^- ✘ the run did not finish' "$draft" --prove "$d/prove-then-cut.log"
t  "prove: a check.sh log given as prove.sh's is refused"    2 "doesn't read as prove\\.sh output" "$draft" --prove "$d/check-pass.log"

# --- run-evals.sh -----------------------------------------------------------------------
st='✔ run-evals: stamped x (1): y' ns='ℹ run-evals: no stamp written: fewer than three runs per case. The pre-push hook will still ask'
suite_log() {   # <suite dir> <passed>/<total> <cost> [stamp line]
	printf 'Evals: %s (plugin, model sonnet, judge sonnet, 3 runs per case, ceiling $8)\n✔ a-trigger  1\n%s cases passed, %s, claude 2.1.332. Results and report: /var/tmp/r\n' "$1" "$2" "$3"
	[ -z "${4:-}" ] || printf '%s\n' "$4"
}
{ echo "Changed since this branch left origin's default branch (abc1234), with no passing run on record: kit-ci kit-dev"; echo
  suite_log /w/plugins/kit-ci 5/5 '$0.98' '✔ run-evals: stamped kit-ci (851f640de891): the pre-push hook won'"'"'t ask'; echo
  suite_log /w/plugins/kit-dev 22/22 '$5.32' '✔ run-evals: stamped kit-dev (2b49118bad9c): the pre-push hook won'"'"'t ask'; echo
  printf 'Eval runs (2 suite(s)). Results: /var/tmp/r/<suite>\n  ✔ kit-ci: 5/5 cases passed, $0.98\n  ✔ kit-dev: 22/22 cases passed, $5.32\n  total: $6.30\n  every suite now has a passing run on record for its content\n'
} >"$d/evals-pass.log"
{ printf 'Evals: /w/plugins/kit-dev (plugin, model sonnet, judge sonnet, 3 runs per case, ceiling $8)\n'
  printf 'ℹ run-evals: flags after --: --case one --runs 20\n'
  printf 'ℹ run-evals: 2 failed run(s): each one'"'"'s trace is in /var/tmp/t/failed-traces\n'
  printf '✘ one  0.9\n      2x reads-it: Read called 0x (expected 1..∞)\n'
  printf '18/20 cases passed, $2.16, claude 2.1.332. Results and report: /var/tmp/r\n'
} >"$d/evals-fail.log"
suite_log /w/plugins/kit-ci 5/5 '$0.98' 'ℹ run-evals: no stamp written: a narrowed run (flags after --). The pre-push hook will still ask for a full run of this suite' >"$d/evals-nostamp.log"
{ printf 'Evals: /w/plugins/kit-ci (plugin, model sonnet, judge sonnet, 3 runs per case, ceiling $8)\n'
  printf '✘ run-evals: the suite didn'"'"'t finish (claude plugin eval exit 3); see /var/tmp/r/eval.log\n'; } >"$d/evals-unfinished.log"
suite_log /w/plugins/kit-ci 5/5 '$0.80  PARTIAL: cost ceiling' 'ℹ run-evals: no stamp written: a partial result. The pre-push hook will still ask' >"$d/evals-partial.log"
# Each guard alone: a log with the stamp line, which the other guards would pass.
suite_log /w/plugins/kit-ci 4/5 '$0.80' "$st" >"$d/evals-short-stamped.log"
{ printf 'Evals: /w/plugins/kit-ci (plugin, model sonnet, judge sonnet, 3 runs per case, ceiling $8)\n'; printf "Couldn't load case b: no prompt.md\n"; printf '5/5 cases passed, $0.98, claude 2.1.332. Results and report: /var/tmp/r\n%s\n' "$st"; } >"$d/evals-load-stamped.log"
{ suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; echo; printf "Eval runs (1 suite(s)). Results: /var/tmp/r/<suite>\n  ✘ kit-ci: its result couldn't be read\n  total: \$0.98\n"; } >"$d/evals-summary-fail.log"
{ suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; echo; printf 'Eval runs (2 suite(s)). Results: /var/tmp/r/<suite>\n  ✔ kit-ci: 5/5 cases passed, $0.98\n  ✘ interrupted: no further suite was started\n  not started: kit-dev\n  total: $0.98\n'; } >"$d/evals-interrupted.log"
{ suite_log /w/plugins/kit-ci 5/5 '$0.98' '✔ run-evals: stamped kit-ci (1): x'; echo; printf 'Eval runs (1 suite(s)). Results: /var/tmp/r/<suite>\n  ✔ kit-ci: 5/5 cases passed, $0.98\n  ✘ interrupted: no further suite was started\n  total: $0.98\n'; } >"$d/evals-interrupted-last.log"
{ suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; suite_log /w/plugins/kit-dev 2/2 '$1.05' "$st"; } >"$d/evals-two.log"
{ printf 'Evals: /w (cross-plugin suite, model sonnet, judge sonnet, 3 runs per case, ceiling $8)\n2/2 cases passed, $0.70, claude 2.1.332. Results and report: /var/tmp/r\n%s\n' "$st"; } >"$d/evals-cross.log"
{ suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; printf 'Evals: /w/plugins/kit-dev (plugin, model haiku, judge sonnet, 1 runs per case, ceiling $8)\n1/1 cases passed, $0.10, claude 2.1.332. Results and report: /var/tmp/r\n%s\n' "$ns"; } >"$d/evals-mixed.log"
suite_log /w/plugins/kit-ci 5/5 '$0.98' >"$d/evals-exit1.log"
{ printf 'Evals: /w/plugins/kit-ci (plugin, model sonnet, judge sonnet, 3 runs per case, ceiling $8)\n'; printf "Couldn't load case b: no prompt.md\n"; printf '5/5 cases passed, $0.98, claude 2.1.332. Results and report: /var/tmp/r\n'; } >"$d/evals-load.log"
{ echo "Changed since this branch left origin's default branch (abc1234), with no passing run on record: kit-ci cross-plugin"; echo
  suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; echo
  printf "✘ run-evals: a case under /w/evals lacks the tag cross-plugin\n\n"
  printf "Eval runs (2 suite(s)). Results: /var/tmp/r/<suite>\n  ✔ kit-ci: 5/5 cases passed, \$0.98\n  ✘ cross-plugin: didn't finish (exit 2), \$0.00 spent\n  total: \$0.98\n  still with no passing run on record: cross-plugin\n"
} >"$d/evals-stopped-early.log"

t  "evals: each suite's line, stamped, exit 0"               0 '^- ✔ kit-dev: 22/22 cases passed, \$5\.32, claude 2\.1\.332; stamped$' "$draft" --evals "$d/evals-pass.log"
t  "evals: …the settings once, when every suite shares them" 0 '^\*\*Evals\*\*: \(model sonnet, judge sonnet, 3 runs per case\)$' "$draft" --evals "$d/evals-pass.log"
t  "evals: …the total from --unstamped's summary"            0 '^- total: \$6\.30$'     "$draft" --evals "$d/evals-pass.log"
tn "evals: …and no local results path"                       0 '/var/tmp'               "$draft" --evals "$d/evals-pass.log"
t  "evals: a failing case is listed under its suite, exit 1" 1 '^  - ✘ one  0\.9$'      "$draft" --evals "$d/evals-fail.log"
t  "evals: …with its graders' lines"                         1 '^    - 2x reads-it: Read called 0x \(expected 1\.\.∞\)$' "$draft" --evals "$d/evals-fail.log"
t  "evals: …the suite marked ✘"                              1 '^- ✘ kit-dev: 18/20 cases passed' "$draft" --evals "$d/evals-fail.log"
t  "evals: flags after -- go with the settings"              1 '\(model sonnet, judge sonnet, 3 runs per case, flags after --: --case one --runs 20\)$' "$draft" --evals "$d/evals-fail.log"
t  "evals: a run with no stamp says why"                     0 '; no stamp: a narrowed run \(flags after --\)$' "$draft" --evals "$d/evals-nostamp.log"
t  "evals: a suite that didn't finish, exit 1"               1 "^- ✘ kit-ci: no result; the suite didn't finish \\(claude plugin eval exit 3\\)\$" "$draft" --evals "$d/evals-unfinished.log"
t  "evals: a partial result is not a pass, even all passed"  1 '^- ✘ kit-ci: 5/5 cases passed, \$0\.80  PARTIAL' "$draft" --evals "$d/evals-partial.log"
t  "evals: an interrupted --unstamped run says so, exit 1"   1 '^- ✘ interrupted: no further suite was started$' "$draft" --evals "$d/evals-interrupted.log"
tn "evals: …and the interrupted line isn't read as a suite"  1 'printed no result of its own' "$draft" --evals "$d/evals-interrupted.log"
t  "evals: interrupted after the last suite passed is still not a pass" 1 '^- ✘ interrupted' "$draft" --evals "$d/evals-interrupted-last.log"
t  "evals: …and what wasn't started"                         1 '^- ✘ not started: kit-dev$' "$draft" --evals "$d/evals-interrupted.log"
t  "evals: two suites with no summary: the total is summed"  0 '^- total: \$2\.03$'     "$draft" --evals "$d/evals-two.log"
t  "evals: the cross-plugin suite is named so"               0 '^- ✔ cross-plugin: 2/2 cases passed' "$draft" --evals "$d/evals-cross.log"
t  "evals: settings that differ go with each suite"          0 '^- ✔ kit-dev: 1/1 cases passed, \$0\.10, claude 2\.1\.332; no stamp: fewer than three runs per case \(model haiku, judge sonnet, 1 runs per case\)$' "$draft" --evals "$d/evals-mixed.log"
t  "evals: fewer cases passed than ran is not a pass, even with a stamp line" 1 '^- ✘ kit-ci: 4/5 cases passed' "$draft" --evals "$d/evals-short-stamped.log"
t  "evals: a case that couldn't load fails the suite, even with a stamp line" 1 '^- ✘ kit-ci: 5/5 cases passed' "$draft" --evals "$d/evals-load-stamped.log"
t  "evals: a suite the --unstamped summary marks ✘ is not a pass" 1 '^- ✘ kit-ci: 5/5 cases passed' "$draft" --evals "$d/evals-summary-fail.log"
t  "evals: a suite with no stamp line didn't exit 0: not a pass" 1 '^- ✘ kit-ci: 5/5 cases passed' "$draft" --evals "$d/evals-exit1.log"
t  "evals: a case that couldn't load is listed, and fails the suite" 1 "^  - Couldn't load case b: no prompt\\.md\$" "$draft" --evals "$d/evals-load.log"
t  "evals: --unstamped: a suite stopped before its first line comes from the summary" 1 "^- ✘ cross-plugin: didn't finish \\(exit 2\\), \\\$0\\.00 spent \\(it printed no result of its own\\)\$" "$draft" --evals "$d/evals-stopped-early.log"
t  "evals: …the suite before it still shows as passed"      1 '^- ✔ kit-ci: 5/5 cases passed, \$0\.98, claude 2\.1\.332; stamped$' "$draft" --evals "$d/evals-stopped-early.log"
t  "evals: …and the error that stopped it is listed"        1 '^- ✘ a case under \(local path\) lacks the tag cross-plugin$' "$draft" --evals "$d/evals-stopped-early.log"
{ printf '✘ run-evals: needs the claude CLI\n\nEval runs (2 suite(s)). Results: /var/tmp/r/<suite>\n  ✘ kit-ci: didn'"'"'t finish (exit 2), $0.00 spent\n  not started, after a suite that didn'"'"'t finish: kit-dev\n  total: $0.00\n'; } >"$d/evals-first-stopped.log"
t  "evals: --unstamped whose first suite stopped early is drafted from its summary" 1 "^- ✘ kit-ci: didn't finish \\(exit 2\\)" "$draft" --evals "$d/evals-first-stopped.log"
t  "evals: …with the error it printed"                       1 '^- ✘ needs the claude CLI$' "$draft" --evals "$d/evals-first-stopped.log"
t  "evals: …and what wasn't started"                         1 "^- ✘ not started, after a suite that didn't finish: kit-dev\$" "$draft" --evals "$d/evals-first-stopped.log"
printf '✔ a-trigger  1\n\nEval runs (1 suite(s)). Results: /var/tmp/r/<suite>\n  ✔ kit-ci: 5/5 cases passed, $0.98\n  total: $0.98\n' >"$d/evals-summary-only.log"
t  "evals: a log with only the summary, all ✔ (saved without 2>&1), is refused" 2 "doesn't read as Evals output" "$draft" --evals "$d/evals-summary-only.log"
printf '✘ b  0.6\n\nEval runs (1 suite(s)). Results: /var/tmp/r/<suite>\n  ✘ kit-ci: 4/5 cases passed, $0.98\n  total: $0.98\n' >"$d/evals-summary-fail-only.log"
printf '✘ run-evals: needs the claude CLI\n' >"$d/evals-error-only.log"
t  "evals: a summary-only log that marks a suite ✘ is drafted as failed" 1 '^- ✘ kit-ci: 4/5 cases passed, \$0\.98 \(it printed no result of its own\)$' "$draft" --evals "$d/evals-summary-fail-only.log"
t  "evals: a lone run-evals error (one suite, no CLI) is drafted as failed" 1 '^- ✘ needs the claude CLI$' "$draft" --evals "$d/evals-error-only.log"
changed() { echo "Changed since this branch left origin's default branch (abc1234), with no passing run on record: $*"; echo; }
{ changed kit-ci kit-dev cross-plugin; suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; } >"$d/evals-cut-between.log"
{ changed kit-ci; suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; } >"$d/evals-cut-summary.log"
{ suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; echo; printf "Eval runs (1 suite(s)). Results: /var/tmp/r/<suite>\n  ✔ kit-ci: 5/5 cases passed, \$0.98\n  total: \$0.98\n  ⚠ couldn't check the stamps again\n"; } >"$d/evals-unchecked.log"
{ echo 'ℹ run-evals: running /opt/stub/claude (KIT_EVAL_CLAUDE), not the pinned claude CLI'; suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; suite_log /w/plugins/kit-dev 2/2 '$1.05' "$st"; } >"$d/evals-standin.log"
t  "evals: an --unstamped log cut off between suites is not a pass" 1 '^- ✘ kit-dev: listed to run, with no result in the log$' "$draft" --evals "$d/evals-cut-between.log"
t  "evals: …naming every suite it lacks"                      1 '^- ✘ cross-plugin: listed to run' "$draft" --evals "$d/evals-cut-between.log"
tn "evals: …and not the one it has"                           1 'kit-ci: listed to run'  "$draft" --evals "$d/evals-cut-between.log"
t  "evals: …nor one cut off before its summary alone"         1 '^- ✘ no summary to its last line' "$draft" --evals "$d/evals-cut-summary.log"
tn "evals: a whole --unstamped log has neither line"          0 'listed to run|no summary' "$draft" --evals "$d/evals-pass.log"
t  "evals: stamps that couldn't be checked again fail the draft" 1 '^- ✘ the summary could not check the stamps again$' "$draft" --evals "$d/evals-unchecked.log"
t  "evals: a suite run with KIT_EVAL_CLAUDE says so"          0 '^- ✔ kit-ci: .*; stamped; run with KIT_EVAL_CLAUDE, not the pinned CLI$' "$draft" --evals "$d/evals-standin.log"
tn "evals: …only the suite that line came before"             0 'kit-dev: .*KIT_EVAL_CLAUDE' "$draft" --evals "$d/evals-standin.log"
tn "evals: …and not the stand-in's local path"                0 '/opt/stub'              "$draft" --evals "$d/evals-standin.log"
{ changed kit-ci; suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; echo; echo 'Eval runs (1 suite(s)). Results: /var/tmp/r/<suite>'; } >"$d/evals-cut-inside.log"
{ suite_log /w/plugins/kit-ci 5/5 '$0.98' "$st"; printf '✘ run-evals: no result was written (claude plugin eval exit 3); log: /var/x/eval.log\n'; } >"$d/evals-path.log"
suite_log /w/plugins/kit-ci 5/5 '$0.98' "ℹ run-evals: no stamp written: /var/x/copy isn't this checkout's own suite. The pre-push hook will still ask" >"$d/evals-path-stamp.log"
t  "evals: a log cut inside its summary is not a pass"       1 '^- ✘ no summary to its last line' "$draft" --evals "$d/evals-cut-inside.log"
t  "evals: an error's local path is replaced"                1 'log: \(local path\)$' "$draft" --evals "$d/evals-path.log"
tn "evals: …and not printed"                                 1 '/var/x'                 "$draft" --evals "$d/evals-path.log"
t  "evals: a no-stamp reason's local path is replaced too"   0 "no stamp: \(local path\) isn't this checkout's own suite$" "$draft" --evals "$d/evals-path-stamp.log"
{ printf 'Evals: /w/plugins/kit-ci (plugin, model sonnet, judge sonnet, 3 runs per case, ceiling $8)\nℹ run-evals: flags after --: --output-dir /var/x/a --config=/var/x/b\n'; printf '5/5 cases passed, $0.98, claude 2.1.332. Results and report: /var/tmp/r\n%s\n' "$ns"; } >"$d/evals-path-flags.log"
t  "evals: paths in the flags after -- are replaced, after a space or =" 0 'flags after --: --output-dir \(local path\) --config=\(local path\)' "$draft" --evals "$d/evals-path-flags.log"
t  "evals: a check.sh log given as evals is refused"         2 "doesn't read as Evals output" "$draft" --evals "$d/check-pass.log"

# --- review-stamp.sh --list ----------------------------------------------------------------
cat >"$d/reviews.log" <<'EOF'
Review rounds on feature/x (1111111..4444444):
  round 1: high 1111111...2222222 (2026-01-02)
  round 2: high 2222222...3333333 (2026-01-03)
Commits:
  2222222 round 1  The work
  3333333 round 2  Round 1's fixes
  4444444 no round  The consistency check's fixes
      touches: docs/plans/a.md, scripts/b.sh
3 commit(s), 1 read by no round
EOF
sed '$d' "$d/reviews.log" >"$d/reviews-cut.log"
printf 'Review rounds on feature/x (1111111..2222222):\n  (none recorded)\nCommits:\n  2222222 no round  The work\n      touches: a\n1 commit(s), 1 read by no round\n' >"$d/reviews-none.log"
printf 'Review rounds on main (1111111..1111111):\n  (none recorded)\nCommits:\n0 commit(s), 0 read by no round\n' >"$d/reviews-empty.log"
t  "reviews: the counts, and whose record it is"             0 '^\*\*Review rounds\*\*: 2 rounds recorded, 1 of 3 commits read by no round \(the author.s record, from `scripts/review-stamp\.sh`\)$' "$draft" --reviews "$d/reviews.log"
t  "reviews: each round with its level, range, and date"     0 '^- round 2: high, `2222222\.\.\.3333333` \(2026-01-03\)$' "$draft" --reviews "$d/reviews.log"
t  "reviews: a commit no round read, with what it touches"   0 '^- no round: `4444444` The consistency check.s fixes \(touches: docs/plans/a\.md, scripts/b\.sh\)$' "$draft" --reviews "$d/reviews.log"
tn "reviews: a commit a round read isn't listed"             0 'The work'               "$draft" --reviews "$d/reviews.log"
t  "reviews: a list cut before its last line is not a pass"  1 '^\*\*Review rounds\*\*: ✘ the list did not finish' "$draft" --reviews "$d/reviews-cut.log"
t  "reviews: commits and no round at all is not a pass"      1 '✘ 0 rounds recorded, 1 of 1 commit read by no round .*: record each round after it returns$' "$draft" --reviews "$d/reviews-none.log"
t  "reviews: no commits and no rounds is"                    0 '0 rounds recorded, 0 of 0 commits read by no round' "$draft" --reviews "$d/reviews-empty.log"
t  "reviews: a check.sh log given as reviews is refused"     2 "doesn't read as Review rounds output" "$draft" --reviews "$d/check-pass.log"

# --- arguments, order, and the exit code ------------------------------------------------
t  "args: --help prints the header down to the exit codes"   0 'Exit: 0 when every log shows a pass' "$draft" --help
tn "args: …and no shellcheck directive"                      0 'shellcheck'             "$draft" --help
t  "args: none is a usage error"                             2 '^usage: test-plan-draft\.sh' "$draft"
t  "args: an unknown one is refused"                         2 'unknown argument: --body' "$draft" --body x
t  "args: a kind with no log is refused"                     2 '--check needs a log file' "$draft" --check
t  "args: a log that isn't there is refused"                 2 "can't read $d/none\\.log" "$draft" --check "$d/none.log"
t  "args: two logs of a kind are named by file name"         0 '^\*\*`scripts/check\.sh` \(check-pass\.log\)\*\*: passed' "$draft" --check "$d/check-pass.log" --check "$d/check-pass.log"
in_order() { "$draft" --evals "$d/evals-nostamp.log" --check "$d/check-pass.log" | grep -E '^\*\*' | tr '\n' ' '; }
t  "args: sections come out in the order given"              0 '^\*\*Evals\*\*: .*\*\*`scripts/check\.sh`\*\*: ' in_order
t  "args: the exit is the worst log's"                       1 'passed, 1400 script-test cases' "$draft" --check "$d/check-pass.log" --prove "$d/prove-surv.log"
t  "args: one log it can't read stops it before it prints"   2 "doesn't read as prove\\.sh output" "$draft" --check "$d/check-pass.log" --prove "$d/other.log"
tn "args: …so no section is printed"                         2 '\*\*`scripts/check'      "$draft" --check "$d/check-pass.log" --prove "$d/other.log"

done_testing
