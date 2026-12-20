#!/usr/bin/env bash
# Drafts the mechanical half of a kit PR's test plan (CLAUDE.md, "Before opening a PR",
# step 6) from the logs the branch's runs saved: what each run printed, put in the form
# a test plan gives it, so no number is copied by hand. The other half stays
# hand-written: what was checked against the tool, the trial run, what each review
# round found and how each finding was resolved, the other-skills search.
#
# Usage:
#   scripts/test-plan-draft.sh [--check <log>]... [--prove <log>]... [--evals <log>]... [--reviews <log>]...
#
# Each log is a run's whole output, stdout and stderr together (`… > <log> 2>&1`):
#   --check  scripts/check.sh: passed or failed, its script-test cases, every ⚠ line.
#            A --fast run, or one whose script tests were skipped (by a switch, or
#            for want of jq) or narrowed (KIT_TESTS_ONLY), isn't the check a test plan records: it's marked ✘
#   --prove  scripts/tests/prove.sh: the count of breaks by result, and its whole
#            table without the Log column (local paths), which the PR's audit reads.
#            A table with no "Logs:" line after it is a run that didn't finish: ✘
#   --evals  scripts/run-evals.sh, one suite or --unstamped: each suite's line (cases,
#            cost, CLI version) with its settings and any flags after `--` (which
#            run-evals.sh prints), whether it was stamped and why not, every failing
#            case with its graders' lines and every case that couldn't load, and the
#            total. A suite passes only with all its cases passed and the stamp line
#            or the "no stamp written" line, which run-evals.sh prints only when it
#            exits 0; with --unstamped, a suite its summary marks ✘ fails too, and one
#            that stopped before its own first line is taken from that summary. An
#            --unstamped log without its summary's last line fails, naming each suite it
#            listed and has no result for, and so does a summary that says the stamps
#            couldn't be checked again. A suite run with KIT_EVAL_CLAUDE says so.
#            A run-evals.sh message's absolute paths are replaced: the draft is public
#   --reviews  scripts/review-stamp.sh --list: each recorded round (its level, its range,
#            its date) and each commit no round read, with what it touches. It's the
#            author's record, and the section says so. ✘ when the list has commits and
#            no round at all, and when it lacks its last line (cut short). Commits no
#            round read are listed, not failed: three rounds is the limit, and the
#            commits after the last one are named for the audit
# Each may be given more than once (a check rerun after fixes, two prove.sh specs);
# their sections come out in the order given, named by the log's file name.
#
# It prints Markdown on stdout, to paste or read into the body file, and changes
# nothing. Exit: 0 when every log shows a pass; 1 when one shows something that isn't
# (the draft still prints, with ✘ on it); 2 on a bad argument, a log it can't read, or
# one that isn't the output it was named as (nothing is printed for a log it can't
# read as what it was named).
# shellcheck disable=SC2329  # the readers are called by name, as "read_$k"
set -uo pipefail
export LC_ALL=C

usage() { echo "usage: test-plan-draft.sh [--check <log>]... [--prove <log>]... [--evals <log>]... [--reviews <log>]..." >&2; exit 2; }
kinds=() logs=()
while [ $# -gt 0 ]; do
	case $1 in
		--check|--prove|--evals|--reviews)
			[ $# -ge 2 ] || { echo "✘ test-plan-draft: $1 needs a log file" >&2; usage; }
			kinds+=("${1#--}"); logs+=("$2"); shift 2 ;;
		-h|--help) sed -n '2,/^# shellcheck/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
		*) echo "✘ test-plan-draft: unknown argument: $1" >&2; usage ;;
	esac
done
[ ${#logs[@]} -gt 0 ] || usage
for l in "${logs[@]}"; do
	[ -f "$l" ] && [ -r "$l" ] || { echo "✘ test-plan-draft: can't read $l" >&2; exit 2; }
done

# How many logs of a kind were given: a section's name gets the file name only then.
count_kind() { local k n=0; for k in "${kinds[@]}"; do [ "$k" != "$1" ] || n=$((n + 1)); done; echo "$n"; }

# Each reader prints the section, and exits 0 (a pass), 1 (shown, but not a pass), or
# 3 (not that kind of log: nothing it printed is used).
read_check() {
	awk '
		/^✔ kit checks passed/ { passed = 1; if ($0 ~ /--fast/) fast = 1 }
		/^✔ script tests: [0-9]+ cases/ { cases = $4; if ($0 ~ /\(only: /) { only = $0; sub(/^.*\(only: /, "", only); sub(/\)$/, "", only) } }
		/^ℹ script tests skipped/ || /^⚠ jq not found: skipping the script tests/ { skipped = 1 }
		/^⚠ / { warn[++nw] = $0 }
		/^✘ / { fail[++nf] = $0 }
		END {
			if (!passed && !nf) exit 3
			if (passed && !fast && !skipped && cases == "") exit 3
			if (only != "") skipped = 1
			if (passed && !fast && !skipped) line = "passed, " cases " script-test cases"
			else if (passed && only != "") line = "✘ passed with only some script tests (KIT_TESTS_ONLY=" only "): run the full check for the test plan"
			else if (passed) line = "✘ passed without the script tests (--fast, or skipped): run the full check for the test plan"
			else line = "✘ failed"
			print line
			for (i = 1; i <= nf; i++) print "- " fail[i]
			for (i = 1; i <= nw; i++) print "- " warn[i]
			exit (passed && !fast && !skipped && !nf) ? 0 : 1
		}' "$1"
}

read_prove() {
	awk '
		/^\| # \| File \| / { open = 1; next }
		/^Logs: / { open = 0; next }
		/^\| [0-9]+ \| / {
			row = $0
			sub(/ \| [^|]*\|$/, " |", row)          # the Log column: a local path
			res = row; sub(/ \|$/, "", res); sub(/.* \| /, "", res)
			n++; rows[n] = row; count[res]++
			next
		}
		/^✘ / { fail[++nf] = $0 }
		END {
			if (!n && !nf) exit 3
			# mutate.sh prints its Logs line last: without it the run stopped partway.
			if (n && open) fail[++nf] = "✘ the run did not finish: no Logs line after its table (stopped, or saved without 2>&1)"
			line = (n + 0) " break" (n == 1 ? "" : "s")
			if (n) {
				line = line ":"; sep = " "
				split("killed killed? SURVIVED", order, " ")
				for (i = 1; i <= 3; i++) if (count[order[i]]) { line = line sep count[order[i]] " " order[i]; sep = ", " }
				for (r in count) if (r != "killed" && r != "killed?" && r != "SURVIVED") { line = line sep count[r] " " r; sep = ", " }
			}
			bad = n - count["killed"]
			if (!n || bad || nf) line = "✘ " line
			print line
			for (i = 1; i <= nf; i++) print "- " fail[i]
			if (n) {
				print ""
				print "| # | File | Mutation | Result |"; print "|---|---|---|---|"
				for (i = 1; i <= n; i++) print rows[i]
			}
			exit (n && !bad && !nf) ? 0 : 1
		}' "$1"
}

read_evals() {
	awk '
		# The draft goes into a public PR body: lines run-evals.sh wrote itself lose their paths.
		function nopath(s) { gsub(/ \/[^ ]+/, " (local path)", s); sub(/^\/[^ ]+/, "(local path)", s); gsub(/=\/[^ ]+/, "=(local path)", s); return s }
		function money(s) { sub(/^\$/, "", s); return int(s * 100 + 0.5) }
		function close_case() { if (cs != "") { cases[ns] = cases[ns] cs; cs = "" } }
		/^Evals: / {
			close_case()
			ns++; if (standin) alt[ns] = 1; standin = 0; head = $0; sub(/^Evals: /, "", head)
			dir = head; sub(/ \(.*$/, "", dir)
			what = head; sub(/^[^(]*\(/, "", what); params = what
			sub(/,.*$/, "", what); sub(/^[^,]*, /, "", params); sub(/, ceiling.*$/, "", params); sub(/\)$/, "", params)
			name = dir; sub(/\/+$/, "", name); sub(/.*\//, "", name)
			suite[ns] = (what == "plugin") ? name : "cross-plugin"; param[ns] = params
			next
		}
		# Both come before the first "Evals:" line, so before the rule that skips that part.
		/^ℹ run-evals: running .*\(KIT_EVAL_CLAUDE\)/ { standin = 1; next }
		/^Changed .*, with no passing run on record:/ { l = $0; sub(/^.*with no passing run on record: */, "", l); nl = split(l, listed, " "); next }
		!ns && !/^(✘ run-evals: |Eval runs \(|  )/ { next }
		/^ℹ run-evals: flags after --: / { l = $0; sub(/^ℹ run-evals: /, "", l); param[ns] = param[ns] ", " nopath(l); next }
		/^✘ [^ ]+  [0-9.]+$/ { close_case(); cs = "  - " $0 "\n"; next }
		/^      / && cs != "" { l = $0; sub(/^ +/, "", l); cs = cs "    - " l "\n"; next }
		/^✔ [^ ]+  [0-9.]+$/ { close_case(); next }
		/^[0-9]+\/[0-9]+ cases passed, / {
			close_case()
			s = $0; sub(/\. Results and report: .*$/, "", s); summary[ns] = s
			split(s, f, " "); split(f[1], pm, "/"); ok[ns] = (pm[1] == pm[2] && pm[2] > 0 && s !~ /PARTIAL/)
			c = s; sub(/^[^$]*/, "", c); sub(/,.*$/, "", c); cents += money(c)
			next
		}
		/^✔ run-evals: stamped / { stamp[ns] = "stamped"; exited0[ns] = 1; next }
		/^(✗|Couldn.t load)/ { close_case(); cases[ns] = cases[ns] "  - " $0 "\n"; loaderr[ns] = 1; next }
		/^ℹ run-evals: no stamp written: / {
			w = $0; sub(/^ℹ run-evals: no stamp written: /, "", w); sub(/\. The pre-push hook.*$/, "", w)
			stamp[ns] = "no stamp: " nopath(w); exited0[ns] = 1; next
		}
		/^✘ run-evals: / {
			close_case(); w = $0; sub(/^✘ run-evals: /, "", w); sub(/;? see .*$/, "", w); w = nopath(w)
			# After a stamp line, an error belongs to the next suite, from before its first line.
			if (!ns || exited0[ns]) orphan[++no] = w; else err[ns] = err[ns] w
			next
		}
		/^Eval runs \(/ { close_case(); insum = 1; next }
		/^  ✘ interrupted/ { stopped = "✘ interrupted: no further suite was started"; next }
		insum && /^  (✔|✘) [^ :]+: / { m = $1; nm = $2; sub(/:$/, "", nm); r = $0; sub(/^  [^ ]+ [^ ]+: /, "", r); smark[nm] = m; srest[nm] = r; sorder[++nsum] = nm; next }
		/^  total: \$[0-9]/ { total = $2 }
		insum && /^  ⚠ couldn.t check the stamps again/ { unchecked = 1 }
		insum && /^  (every suite now has|still with no passing|⚠ couldn.t check)/ { ended = 1 }
		/^  not started/ { l = $0; sub(/^ +/, "", l); notstarted = "✘ " l }
		/^  still with no passing run on record:/ { l = $0; sub(/^ +/, "", l); left = l }
		END {
			close_case()
			# With no suite of its own, the log holds only the summary (saved without
			# 2>&1, or cut short): it can show a failure, never a pass.
			sfail = 0; for (j = 1; j <= nsum; j++) if (smark[sorder[j]] != "✔") sfail = 1
			if (!ns && !no && !sfail) exit 3
			same = 1; for (i = 2; i <= ns; i++) if (param[i] != param[1]) same = 0
			if (ns) print "(" (same ? param[1] : "settings per suite below") ")"
			else print "(no suite printed a result of its own)"
			bad = 0
			for (i = 1; i <= ns; i++) {
				seen[suite[i]] = 1
				good = ok[i] && err[i] == "" && exited0[i] && !loaderr[i] && smark[suite[i]] != "✘"
				if (!good) bad = 1
				line = (good ? "✔ " : "✘ ") suite[i] ": " (summary[i] != "" ? summary[i] : "no result")
				if (err[i] != "") line = line "; " err[i]
				if (stamp[i] != "") line = line "; " stamp[i]
				if (alt[i]) line = line "; run with KIT_EVAL_CLAUDE, not the pinned CLI"
				if (!same) line = line " (" param[i] ")"
				print "- " line
				printf "%s", cases[i]
			}
			for (j = 1; j <= nsum; j++) if (!seen[sorder[j]]) { print "- " smark[sorder[j]] " " sorder[j] ": " srest[sorder[j]] " (it printed no result of its own)"; if (smark[sorder[j]] != "✔") bad = 1 }
			for (j = 1; j <= no; j++) { print "- ✘ " orphan[j]; bad = 1 }
			if (stopped != "") { print "- " stopped; bad = 1 }
			if (notstarted != "") { print "- " notstarted; bad = 1 }
			# --unstamped lists its suites first and ends with a summary.
			if (nl && !ended) {
				for (j = 1; j <= nl; j++) if (!seen[listed[j]]) print "- ✘ " listed[j] ": listed to run, with no result in the log"
				print "- ✘ no summary to its last line: the run did not finish, or the log was cut off"; bad = 1
			}
			if (unchecked) { print "- ✘ the summary could not check the stamps again"; bad = 1 }
			if (ns > 1 || nsum) print "- total: " (total != "" ? total : sprintf("$%d.%02d", cents / 100, cents % 100))
			if (left != "") print "- " left
			exit bad
		}' "$1"
}

read_reviews() {
	awk '
		/^Review rounds on / { seen = 1; next }
		!seen { next }
		/^  round [0-9]+: / {
			l = $0; sub(/^  round /, "", l); num = l; sub(/:.*$/, "", num); sub(/^[0-9]+: /, "", l)
			lvl = l; sub(/ .*$/, "", lvl); rng = l; sub(/^[^ ]+ /, "", rng); day = rng; sub(/ .*$/, "", rng); sub(/^[^ ]+ /, "", day)
			round[++nr] = "- round " num ": " lvl ", `" rng "` " day
			next
		}
		/^  [0-9a-f]+ no round  / { l = $0; sub(/^  /, "", l); id = l; sub(/ .*$/, "", id); sub(/^[0-9a-f]+ no round  /, "", l); un[++nu] = "- no round: `" id "` " l; next }
		/^      touches: / && nu { l = $0; sub(/^ +/, "", l); un[nu] = un[nu] " (" l ")"; next }
		/^[0-9]+ commit\(s\), [0-9]+ read by no round$/ { total = $1; unread = $3; ended = 1 }
		END {
			if (!seen) exit 3
			bad = 0
			if (!ended) { print "✘ the list did not finish: no count on its last line (cut short, or not review-stamp.sh --list output)"; bad = 1 }
			else {
				line = (nr + 0) " round" (nr == 1 ? "" : "s") " recorded, " unread " of " total " commit" (total == 1 ? "" : "s") " read by no round (the author'"'"'s record, from `scripts/review-stamp.sh`)"
				if (!nr && total > 0) { line = "✘ " line ": record each round after it returns"; bad = 1 }
				print line
			}
			for (i = 1; i <= nr; i++) print round[i]
			for (i = 1; i <= nu; i++) print un[i]
			exit bad
		}' "$1"
}

title() {
	case $1 in check) echo "\`scripts/check.sh\`" ;; prove) echo "prove.sh" ;; evals) echo "Evals" ;; reviews) echo "Review rounds" ;; esac
}

worst=0 out=""
for i in "${!logs[@]}"; do
	k=${kinds[$i]} l=${logs[$i]}
	body=$("read_$k" "$l"); rc=$?
	if [ "$rc" -eq 3 ] || [ "$rc" -gt 1 ]; then
		echo "✘ test-plan-draft: $l doesn't read as $(title "$k" | tr -d '\`') output (run with --$k: is it the whole output, with 2>&1?)" >&2
		exit 2
	fi
	[ "$rc" -le "$worst" ] || worst=$rc
	name=$(title "$k")
	[ "$(count_kind "$k")" -le 1 ] || name="$name ($(basename "$l"))"
	out="$out**$name**: $body

"
done
printf '%s' "$out"
exit "$worst"
