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
# The unmutated runs have no limit: a test command that hangs on the unmutated code
# stalls the run before anything is changed (Ctrl-C ends it).
#
# Each mutation's test run has a time limit, so a mutant that loops forever can't hang
# the run with its file still broken: MUTATE_TIMEOUT seconds if set (a whole number;
# 0 means none), otherwise ten times how long the command took on the unmutated code,
# and never under 60 seconds. When it runs out, the command's whole process group is
# stopped (TERM, then KILL for what is left two seconds later), the file is restored as usual, and the
# row says "timed out": the test didn't pass, so it isn't a survivor, but read its log,
# since a test that only times out is a weak catch. A command that starts processes in
# a group of its own can leave those running. The command runs in a session of its own,
# so it has no controlling terminal: opening /dev/tty fails. macOS has no `timeout` command, so the
# limit comes from perl (on macOS and on GitHub's runners). Without a working perl and
# with no MUTATE_TIMEOUT set, the run goes ahead with no limit, as with MUTATE_TIMEOUT=0,
# and says so; a MUTATE_TIMEOUT above 0 with no working perl is refused before anything
# changes. Ctrl-C, a TERM from a tool that
# gives up on the run, or a HUP stops the mutant's test and restores the file at once
# (with MUTATE_TIMEOUT=0, once the test exits); a signal ignored when the run started,
# as nohup ignores HUP, is left ignored. A KILL can't be caught: it leaves the
# file mutated (the work dir has the backup) and the test running in its group, whose
# id is in the work dir's running.pgid (`kill -- -<id>`). Every run of a test command,
# the unmutated one and the one after the restores included, goes through the same
# wrapper, with stdin from /dev/null and Ctrl-C's signals at their defaults, so it
# runs the same way each time; a wrapper that can't start the test (fork or exec failed)
# fails the unmutated run before anything is changed.
#
# After the last mutation each distinct test command runs once more on the restored
# code. That proves the suite is green again and rebuilds anything the command builds,
# so build output on disk doesn't come from the last mutation.
#
# Exit: 0 none survived (each killed, killed?, or timed out), 1 any survived, 2 no
# mutation was left applied: a bad spec, a MUTATE_TIMEOUT that isn't a whole number,
# a MUTATE_TIMEOUT above 0 with no working perl, a baseline command failed, or the time
# limit's wrapper couldn't start a test before any mutation; and a test command
# that rewrote a spec'd file before its mutation (that rewrite stays; earlier mutations
# are restored); 3 a backup or restore failed, a test command fails or runs out of time
# on the restored code, or the wrapper failed after a mutation (the message says what to
# do); 130 stopped by Ctrl-C, TERM, or HUP (the file is restored).
set -uo pipefail

[ $# -ge 1 ] && [ $# -le 2 ] && [ -f "$1" ] || { echo "usage: mutate.sh <spec-file> [<work-dir>]" >&2; exit 2; }
spec=$1
if [ $# -eq 2 ]; then
	work=${2%/}; mkdir -p "$work" || exit 2
	work=$(mktemp -d "$work/mutate.XXXXXX") || exit 2
else
	tmp=${TMPDIR:-/tmp}; work=$(mktemp -d "${tmp%/}/mutate.XXXXXX") || exit 2
fi
limit_env=${MUTATE_TIMEOUT-}
if [ -n "$limit_env" ] && ! [[ $limit_env =~ ^[0-9]{1,6}$ ]]; then
	echo "✘ MUTATE_TIMEOUT must be a whole number of seconds (0 for no limit): $limit_env" >&2; exit 2
fi
# 00 is 0, 010 is ten (not octal).
[ -z "$limit_env" ] || limit_env=$((10#$limit_env))
# The limit comes from perl. Perl that is there but can't load what the wrapper uses (a
# split package, a bad PERL5OPT) would otherwise look like the user's test failing on the
# unmutated code, so it is tried here. With no limit asked for, a missing or broken perl
# means no limit, said so; a limit asked for is refused rather than quietly not applied.
no_limit_why=""
if [ "$limit_env" != 0 ]; then
	if ! command -v perl >/dev/null; then
		no_limit_why="no perl on PATH"
	elif ! perl_err=$(perl -e 'use POSIX qw(:sys_wait_h :signal_h setsid); 1' 2>&1); then
		no_limit_why="the perl here can't load what the time limit needs (${perl_err%%$'\n'*})"
	fi
fi
if [ -n "$no_limit_why" ]; then
	if [ -n "$limit_env" ]; then
		echo "✘ MUTATE_TIMEOUT=$limit_env needs perl, but $no_limit_why: fix that, or set MUTATE_TIMEOUT=0 to run with no limit" >&2; exit 2
	fi
	echo "⚠ $no_limit_why: no time limit on the mutations' tests, so a mutant that hangs will hang the run (install perl, or set MUTATE_TIMEOUT=0 to say you want none)" >&2
	limit_env=0
fi
echo "Work dir (backups and logs): $work" >&2
backup="" target="" child="" mutated=0

# Stop a time-limited test still running (its perl stops the test's process group).
stop_child() {
	# A signal between starting the wrapper and noting its id: the shell's one live job
	# (not $!, which can be an earlier run's pid, reaped and perhaps reused, or unset).
	[ -n "$child" ] || child=$(jobs -p | tail -n 1)
	[ -n "$child" ] || return 0
	kill -TERM "$child" 2>/dev/null
	wait "$child" 2>/dev/null
	child=""
}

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
# A signal's exit runs the EXIT trap, which stops the test and restores the file. It
# ignores further signals first: a second Ctrl-C or HUP would otherwise end it before
# the restore.
trap "trap '' INT TERM HUP; stop_child; restore" EXIT
trap 'exit 130' INT TERM HUP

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

# run_limited <seconds> <command> <log>: the command under bash -c, output to <log>,
# stdin from /dev/null. With MUTATE_TIMEOUT=0, plain bash in the foreground. Otherwise
# perl runs it in a session and process group of its own, in the background (so a trapped signal
# interrupts the wait at once), and stops that group when the time runs out (0
# seconds: never): exit 124, with a line saying so at the end of the log. The child
# gets INT and QUIT back at their defaults (a background command starts with both
# ignored, and exec keeps that). Ctrl-C and HUP reach the group through perl, since
# it isn't the terminal's foreground group. The wrapper's own failure (fork, exec)
# exits 125 with a "mutate.sh: wrapper" line.
run_limited() {
	if [ "$limit_env" = 0 ]; then bash -c "$2" >"$3" 2>&1 </dev/null; return; fi
	rm -f "$work/timed-out"
	perl -e '
		use POSIX qw(:sys_wait_h :signal_h setsid);
		my ($limit, $cmd, $pgfile, $marker) = @ARGV;
		sub fail { print "\nmutate.sh: wrapper: $_[0]\n"; exit 125 }
		# Hold these until the handlers below are in place: one that came in between would
		# end the wrapper and leave the test running.
		my $held = POSIX::SigSet->new(SIGINT, SIGTERM, SIGHUP);
		sigprocmask(SIG_BLOCK, $held);
		my $pid = fork;
		fail("fork failed: $!") unless defined $pid;
		if (!$pid) {
			# A session of its own, not only a group: with no controlling terminal, a test
			# that touches /dev/tty gets an error, not a stop that nothing would end.
			setsid() != -1 or fail("setsid failed: $!");
			$SIG{INT} = $SIG{QUIT} = "DEFAULT";
			sigprocmask(SIG_UNBLOCK, $held);
			exec "bash", "-c", $cmd;
			fail("exec failed: $!");
		}
		if (open(my $fh, ">", $pgfile)) { print $fh "$pid\n"; close $fh }
		sub finish { exit(($? & 127) ? 128 + ($? & 127) : $? >> 8) }
		sub stop {
			# The child itself if its group is not there yet (stopped right after the fork).
			kill("TERM", -$pid) || kill("TERM", $pid);
			# Wait for the whole group, not only its leader, which may die first. Reap
			# the leader in the loop: dead and unreaped, it still counts as the group.
			for (1 .. 20) { waitpid($pid, WNOHANG); last unless kill 0, -$pid; select(undef, undef, undef, 0.1) }
			kill "KILL", -$pid;
			waitpid($pid, 0);
		}
		# TERM always: it is how mutate.sh stops the wrapper. INT and HUP only when not
		# ignored at start (nohup ignores HUP; bash ignores INT for a background command):
		# mutate.sh cannot trap those either, and would count the stop as a kill.
		$SIG{TERM} = sub { stop(); exit 130 };
		for my $s (qw(INT HUP)) { $SIG{$s} = $SIG{TERM} unless ($SIG{$s} // "") eq "IGNORE" }
		# The marker says the limit stopped it: the last line of the log cannot, since a
		# process the test put in a session of its own can write after it.
		# The alarm can land just after the test finished and before waitpid returned: a test
		# that passed must not be recorded as stopped.
		$SIG{ALRM} = sub { finish() if waitpid($pid, WNOHANG) == $pid; if (open(my $m, ">", $marker)) { close $m } stop(); print "\nmutate.sh: stopped after $limit s (the time limit)\n"; exit 124 };
		sigprocmask(SIG_UNBLOCK, $held);
		alarm $limit;
		waitpid($pid, 0);
		alarm 0;
		finish();
	' "$1" "$2" "$work/running.pgid" "$work/timed-out" >"$3" 2>&1 </dev/null &
	child=$!
	wait "$child"
	local rc=$?
	child=""
	rm -f "$work/running.pgid"
	if [ "$rc" -eq 125 ] && grep -q '^mutate\.sh: wrapper: ' <<<"$(tail -n 1 "$3")"; then
		if [ "$mutated" -eq 0 ]; then
			echo "✘ couldn't run a test command under its time limit: $(tail -n 1 "$3"). Nothing was changed; see $3" >&2
			exit 2
		fi
		echo "✘ couldn't run a test command under its time limit: $(tail -n 1 "$3"). Files are restored; see $3" >&2
		exit 3
	fi
	return "$rc"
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
took=()       # seconds each distinct command took, by that index
for i in "${!cmds[@]}"; do
	case "$checked" in *$'\n'"${cmds[$i]}"$'\n'*) continue ;; esac
	checked+="${cmds[$i]}"$'\n'
	distinct+=("$i")
	started=$SECONDS
	if ! run_limited 0 "${cmds[$i]}" "$work/baseline-$i.log"; then
		echo "✘ test command fails on the unmutated code: ${cmds[$i]}" >&2
		echo "  see $work/baseline-$i.log; nothing was changed" >&2
		exit 2
	fi
	took[i]=$((SECONDS - started))
done

echo "| # | File | Mutation | Result | Log |"
echo "|---|---|---|---|---|"
summary="$work/summary.tsv"
printf '#\tfile\tresult\tlog\n' >"$summary" || { echo "✘ couldn't write $summary; nothing was changed" >&2; exit 2; }
echo "Summary (TSV): $summary" >&2
# Error text that usually means the mutated code never ran: it didn't parse, compile,
# or load. Matched without regard to case. A hint, not a verdict (see the header).
not_run='syntax ?error|parse ?error|unexpected token|indentationerror|transform failed|failed to (resolve|parse|compile)|could not (resolve|compile)|cannot find module|module not found|modulenotfounderror|importerror|error TS[0-9]+|error\[E[0-9]+\]|compilation (failed|error)|cannot find symbol|fatal error'
# Whether the limit stopped the run that exited $1: the wrapper left its marker.
stopped_by_limit() {
	[ "$1" -eq 124 ] && [ -e "$work/timed-out" ]
}
# The index of the first mutation that uses mutation $1's command.
first_with() {
	local j
	for j in "${distinct[@]}"; do
		[ "${cmds[$j]}" = "${cmds[$1]}" ] && { echo "$j"; return; }
	done
}
# The time limit for mutation $1, in seconds (0: none).
limit_for() {
	local t
	if [ -n "$limit_env" ]; then echo "$limit_env"; return; fi
	t=$(( ${took[$(first_with "$1")]} * 10 ))
	[ "$t" -ge 60 ] || t=60
	echo "$t"
}
if [ -n "$no_limit_why" ]; then
	echo "Time limit per mutation: none ($no_limit_why)" >&2
elif [ "$limit_env" = 0 ]; then
	echo "Time limit per mutation: none (MUTATE_TIMEOUT=0)" >&2
elif [ -n "$limit_env" ]; then
	echo "Time limit per mutation: $limit_env s (MUTATE_TIMEOUT)" >&2
else
	for j in "${distinct[@]}"; do
		echo "Time limit per mutation: $(limit_for "$j") s for ${cmds[$j]} (ten times its unmutated run of ${took[$j]} s, at least 60 s)" >&2
	done
fi
survived=0 doubtful=0 slow=0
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
	backup="$work/backup-$i" mutated=1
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
	run_limited "$(limit_for "$i")" "${cmds[$i]}" "$log"; rc=$?
	if [ "$rc" -eq 0 ]; then
		result="SURVIVED"; survived=1
	elif stopped_by_limit "$rc"; then
		result="timed out"; slow=1
	elif grep -Eiq "$not_run" "$log" && ! grep -Eiq "$not_run" "$work/baseline-$(first_with "$i").log"; then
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
	run_limited "$(limit_for "$j")" "${cmds[$j]}" "$work/after-$j.log"; rc=$?
	if [ "$rc" -ne 0 ]; then
		if stopped_by_limit "$rc"; then
			echo "✘ after the restore, the time limit ($(limit_for "$j") s) stopped the test command: ${cmds[$j]}" >&2
			echo "  if it just needs longer, set MUTATE_TIMEOUT higher (0: no limit)" >&2
		else
			echo "✘ after the restore, the test command fails: ${cmds[$j]}" >&2
		fi
		echo "  see $work/after-$j.log. The source files are restored; rebuild or clean by hand before trusting any output." >&2
		exit 3
	fi
done
echo "Logs: $work (delete it when you're done)" >&2
[ $doubtful -eq 0 ] || echo "killed? = that log shows a syntax, compile, or import error the passing run didn't. If the test never ran, rewrite the mutation; if the command is itself a compile or build gate, it's a real kill." >&2
# On stdout, beside the table: a timed-out row is a weak catch, easy to miss on stderr.
if [ $slow -ne 0 ]; then
	echo
	echo "timed out = the test didn't finish within the limit (MUTATE_TIMEOUT, or ten times its unmutated run and at least 60 s): it didn't pass, but read its log; a test that catches a mutation only by hanging is a weak one."
fi
[ $survived -eq 0 ]
