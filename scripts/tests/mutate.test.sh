#!/usr/bin/env bash
# shellcheck disable=SC2016  # patterns here hold literal backticks
# Cases for plugins/kit-testing/skills/review-tests/mutate.sh. The "code" is a text
# file and the "tests" are grep commands, so each case controls exactly why a test
# passes or fails.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
mutate=$KIT/plugins/kit-testing/skills/review-tests/mutate.sh
# A caller's limit (prove.sh runs these cases under mutate.sh itself) mustn't change the defaults here.
unset MUTATE_TIMEOUT

cd "$T" || exit 2
src() { printf 'total = price + tax\nlabel = "a | b"\nlimit = 10\n' >calc.txt; }
src; cp calc.txt calc.orig
# spec <file> <line>...: write a spec; each line's fields are separated by "|" here and
# by TABs in the file.
spec() { local f=$1; shift; printf '%s\n' "$@" | tr '|' '\t' >"$f"; }
run() { "$mutate" "$1" "$T/work"; }
intact() { cmp -s calc.txt calc.orig && echo "source is byte-identical"; }

has_plus="grep -q 'price + tax' calc.txt"
always="true"
# A test that "fails" the way a broken build does: an error message, no assertion.
# (No "|" in it: the spec helper below turns those into TABs.)
broken_build="grep -q 'price + tax' calc.txt && exit 0; echo 'SyntaxError: Unexpected token'; exit 1"

# --- results ---------------------------------------------------------------------------
spec ok.tsv "calc.txt|price + tax|price - tax|$has_plus"
t  "a mutation the test catches is killed"          0 '\| 1 \| `calc.txt` \| `price \+ tax` → `price - tax` \| killed \|' run ok.tsv
t  "…and the source is restored exactly"            0 'byte-identical'      intact
spec survive.tsv "calc.txt|limit = 10|limit = 11|$has_plus"
t  "a mutation the test misses SURVIVED, exit 1"    1 '\| SURVIVED \|'      run survive.tsv
t  "…and the source is restored exactly"            0 'byte-identical'      intact
spec doubtful.tsv "calc.txt|price + tax|price +* tax|$broken_build"
t  "a kill whose log is a syntax error is marked"   0 '\| killed\? \|'      run doubtful.tsv
t  "…with a line saying what to check"              0 'If the test never ran, rewrite the mutation' run doubtful.tsv
spec shouty.tsv "calc.txt|price + tax|price +* tax|grep -q 'price + tax' calc.txt && exit 0; echo '[ERROR] COMPILATION ERROR :'; exit 1"
t  "…whatever the case of the error text"           0 '\| killed\? \|'      run shouty.tsv
# The same words in the passing run's output are just this suite's normal noise.
spec noisy.tsv "calc.txt|price + tax|price - tax|echo 'test: rejects bad JSON with a SyntaxError'; grep -q 'price + tax' calc.txt"
t  "error words the passing run prints too don't count" 0 '\| killed \|'    run noisy.tsv
t  "…and the source is restored exactly"            0 'byte-identical'      intact
spec mixed.tsv "calc.txt|price + tax|price - tax|$has_plus" "calc.txt|limit = 10|limit = 11|$has_plus" "# a comment" "" "calc.txt|tax|vat|$has_plus"
t  "rows are numbered; comments and blanks skipped" 1 '\| 3 \| `calc.txt` \| `tax` → `vat` \| killed \|' run mixed.tsv
t  "any survivor makes the run exit 1"              1 '\| 2 \| .* SURVIVED' run mixed.tsv
spec mixed_ok.tsv "calc.txt|price + tax|price - tax|$has_plus" "# a comment" "calc.txt|limit = 10|limit = 11|grep -q 'limit = 10' calc.txt" "calc.txt|tax|vat|$has_plus"

# --- after the last mutation -------------------------------------------------------------
# A test command that builds: afterwards the build must come from the restored source.
spec builds.tsv "calc.txt|price + tax|price - tax|cp calc.txt built.txt && grep -q 'price + tax' built.txt"
fresh_build() { run builds.tsv >/dev/null 2>&1; cmp -s built.txt calc.orig && echo "build output matches the restored source"; }
t  "the command runs once more on the restored code" 0 'matches the restored source' fresh_build
# A command that passes once and then never again: green at the start, red at the end.
spec flaky.tsv "calc.txt|price + tax|price - tax|n=\$(cat count 2>/dev/null); echo x >>count; test -z \"\$n\""
t  "a command that fails on the restored code: exit 3" 3 'after the restore, the test command fails' run flaky.tsv
rm -f count

# --- the time limit on each mutation ----------------------------------------------------------
# A mutant that hangs: the unmutated code passes at once; the mutated one waits on a
# background child that would leave late.txt behind if its process group survived.
hang="grep -q 'price + tax' calc.txt && exit 0; (sleep 3; touch late.txt) & wait"
spec hang.tsv "calc.txt|price + tax|price - tax|$hang"
limited() { MUTATE_TIMEOUT=1 "$mutate" "$1" "$T/work"; }
t  "time limit: a hanging mutation is timed out, not a survivor" 0 '\| 1 \| `calc.txt` \| `price \+ tax` → `price - tax` \| timed out \|' limited hang.tsv
t  "time limit: …and the source is restored exactly" 0 'byte-identical'      intact
t  "time limit: …and the run says to read its log"  0 'timed out = the test didn.t finish within the limit' limited hang.tsv
limited_stdout() { MUTATE_TIMEOUT=1 "$mutate" hang.tsv "$T/work" 2>/dev/null; }
t  "time limit: …on stdout, beside the table"       0 'timed out = the test didn.t finish within the limit' limited_stdout
hang_log() { local out; out=$(limited hang.tsv 2>&1); tail -n 1 "$(sed -n 's/^| 1 | .* | \(\/.*run-0\.log\) |$/\1/p' <<<"$out")"; }
t  "time limit: the log's last line says the limit stopped it" 0 '^mutate\.sh: stopped after 1 s \(the time limit\)$' hang_log
group_stopped() { rm -f late.txt; limited hang.tsv >/dev/null 2>&1; sleep 3; [ ! -e late.txt ] && echo "nothing the test started ran on"; }
t  "time limit: the test's whole process group is stopped" 0 'nothing the test started ran on' group_stopped
t  "time limit: MUTATE_TIMEOUT is the limit when set" 0 'Time limit per mutation: 1 s \(MUTATE_TIMEOUT\)' limited hang.tsv
spec own124.tsv "calc.txt|price + tax|price - tax|grep -q 'price + tax' calc.txt && exit 0; exit 124"
t  "time limit: a test that exits 124 by itself is killed, not timed out" 0 '\| killed \|' limited own124.tsv
t  "time limit: by default, at least 60 s"          0 'Time limit per mutation: 60 s for grep -q .price \+ tax. calc\.txt \(ten times its unmutated run of [01] s, at least 60 s\)' run ok.tsv
spec slow.tsv "calc.txt|price + tax|price - tax|grep -q 'price + tax' calc.txt && sleep 7 && exit 0; exit 1"
# SECONDS counts whole-second ticks, so the 7 s run can measure 7 or 8 (more under load).
tenfold() {
	local out limit took
	out=$(run slow.tsv 2>&1) || return 1
	limit=$(sed -n 's/^Time limit per mutation: \([0-9]*\) s for .*/\1/p' <<<"$out")
	took=$(sed -n 's/.*(ten times its unmutated run of \([0-9]*\) s, at least 60 s)$/\1/p' <<<"$out")
	[ -n "$took" ] && [ "$took" -ge 7 ] && [ "$limit" = "$((took * 10))" ] && echo "limit $limit s is ten times the $took s run"
}
t  "time limit: by default, ten times the unmutated run" 0 '^limit [0-9]+0 s is ten times the [0-9]+ s run$' tenfold
nolimit() { MUTATE_TIMEOUT=0 "$mutate" "$1" "$T/work"; }
t  "time limit: MUTATE_TIMEOUT=0 means none"        0 'Time limit per mutation: none \(MUTATE_TIMEOUT=0\)' nolimit ok.tsv
# A PATH with every tool the script and its test commands use, and no perl.
mkdir -p "$T/noperl"
for tool in bash cat cp cmp grep mkdir mktemp rm sed tail; do ln -s "$(type -P "$tool")" "$T/noperl/$tool"; done
noperl() { PATH="$T/noperl" MUTATE_TIMEOUT=$1 "$T/noperl/bash" "$mutate" ok.tsv "$T/work"; }
# With no limit asked for, no perl means no limit, said so; a limit asked for is refused.
t  "time limit: with no perl, the run goes ahead and says it has no limit" 0 'Time limit per mutation: none \(no perl on PATH\)' noperl ''
t  "time limit: …with a warning that says how to silence it" 0 'no perl on PATH.*no time limit.*MUTATE_TIMEOUT=0' noperl ''
t  "time limit: …and the mutations still run"       0 '\| killed \|'      noperl ''
t  "time limit: a limit asked for, with no perl, is refused" 2 'MUTATE_TIMEOUT=5 needs perl, but no perl on PATH' noperl 5
t  "time limit: …before changing anything"          0 'byte-identical'      intact
t  "time limit: …which MUTATE_TIMEOUT=0 lets go ahead" 0 '\| killed \|'      noperl 0
t  "time limit: …and so does 00, which is the same" 0 'Time limit per mutation: none \(MUTATE_TIMEOUT=0\)' noperl 00
badlimit() { MUTATE_TIMEOUT=$1 "$mutate" ok.tsv "$T/work"; }
t  "time limit: a MUTATE_TIMEOUT that isn't a whole number" 2 'MUTATE_TIMEOUT must be a whole number of seconds \(0 for no limit\): 1\.5$' badlimit 1.5
t  "time limit: …and a source left unchanged by it" 0 'byte-identical'      intact
t  "time limit: an empty MUTATE_TIMEOUT is the default" 0 'Time limit per mutation: 60 s for'  badlimit ''
# A tool that gives up on the run sends TERM to mutate.sh alone: the hanging test must
# not hold up the restore until its limit (60 s here).
# signal_mid_run <signal> [group]: send it to mutate.sh alone, or with "group" to the
# process group mutate.sh leads (mutate.sh and its perl: what a closed terminal hangs up).
signal_mid_run() {
	local sig=$1 pid rc said="" n=0 pgid=""
	rm -f late.txt
	# A work dir of its own: earlier cases leave their run logs in $T/work.
	local wd; wd=$(mktemp -d "$T/mid.XXXXXX")
	if [ "${2:-}" = group ]; then
		perl -e '$SIG{HUP} = $SIG{TERM} = "DEFAULT"; setpgrp(0, 0); exec @ARGV' "$mutate" hang.tsv "$wd" >/dev/null 2>&1 & pid=$!
	else
		# HUP and TERM at their defaults whatever the suite inherited (under nohup, HUP is ignored).
		perl -e '$SIG{HUP} = $SIG{TERM} = "DEFAULT"; exec @ARGV' "$mutate" hang.tsv "$wd" >/dev/null 2>&1 & pid=$!
	fi
	# The unmutated run writes running.pgid too: wait for the mutation's own log first.
	while ! ls "$wd"/mutate.*/run-0.log >/dev/null 2>&1 && [ $n -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
	while [ -z "$pgid" ] && [ $n -lt 200 ]; do sleep 0.1; n=$((n + 1)); pgid=$(cat "$wd"/mutate.*/running.pgid 2>/dev/null); done
	[ -n "$pgid" ] && kill -0 -- "-$pgid" 2>/dev/null && said+="running.pgid names a live group; "
	sleep 0.5; SECONDS=0
	if [ "${2:-}" = group ]; then kill -"$sig" -- "-$pid"; else kill -"$sig" "$pid"; fi
	wait "$pid"; rc=$?
	[ "$SECONDS" -le 5 ] && said+="stopped in under 5 s; "
	cmp -s calc.txt calc.orig && said+="source is byte-identical; "
	sleep 3; [ ! -e late.txt ] && said+="nothing the test started ran on"
	echo "$said"; rm -rf "$wd"; return "$rc"
}
t  "time limit: a TERM mid-run stops the test and restores at once" 130 '^running.pgid names a live group; stopped in under 5 s; source is byte-identical; nothing the test started ran on$' signal_mid_run TERM
t  "time limit: a HUP mid-run does the same"        130 '^running.pgid names a live group; stopped in under 5 s; source is byte-identical; nothing the test started ran on$' signal_mid_run HUP
t  "time limit: a HUP to the whole group (a closed terminal) too" 130 '^running.pgid names a live group; stopped in under 5 s; source is byte-identical; nothing the test started ran on$' signal_mid_run HUP group
# A signal that lands while the wrapper is starting the test must not leave it running.
# The window is widened by a fork that holds the wrapper for 2 s after the test starts.
cat >"$T/SlowFork.pm" <<'PM'
package SlowFork;
BEGIN { *CORE::GLOBAL::fork = sub { my $p = CORE::fork(); select(undef, undef, undef, 2) if $p; $p } }
1;
PM
spec early.tsv "calc.txt|price + tax|price - tax|sleep 4; touch late.txt; grep -q 'price + tax' calc.txt"
early_term() {
	local pid rc wd; wd=$(mktemp -d "$T/mid.XXXXXX"); rm -f late.txt
	PERL5LIB="$T" PERL5OPT=-MSlowFork "$mutate" early.tsv "$wd" >/dev/null 2>&1 & pid=$!
	sleep 1; kill -TERM "$pid"; wait "$pid"; rc=$?
	sleep 5; [ ! -e late.txt ] && echo "the test did not run on"
	rm -rf "$wd"; return "$rc"
}
t  "time limit: a TERM while the test is starting still stops it" 130 'the test did not run on' early_term
# The test's processes get TERM first, all of them (a chance to clean up), and those
# that ignore it get KILL. late.txt shows a survivor; termed.txt, a TERM handled.
spec graceful.tsv "calc.txt|price + tax|price - tax|grep -q 'price + tax' calc.txt && exit 0; (trap 'touch termed.txt; exit 1' TERM; sleep 3 & wait) & wait"
graceful() { rm -f termed.txt; limited graceful.tsv >/dev/null 2>&1; sleep 1; [ -e termed.txt ] && echo "the test's child got TERM"; }
t  "time limit: every process of the test gets TERM first" 0 "the test's child got TERM" graceful
spec stubborn.tsv "calc.txt|price + tax|price - tax|grep -q 'price + tax' calc.txt && exit 0; (trap '' TERM; sleep 6; touch late.txt) & wait"
stubborn() { rm -f late.txt; limited stubborn.tsv >/dev/null 2>&1; sleep 5; [ ! -e late.txt ] && echo "a child that ignored TERM was killed"; }
t  "time limit: a process that ignores TERM gets KILL" 0 'a child that ignored TERM was killed' stubborn
# The whole group gets the two seconds, not only its leader: here the leader dies of
# TERM at once, and a child of it needs 0.5 s to clean up.
spec cleanup.tsv "calc.txt|price + tax|price - tax|grep -q 'price + tax' calc.txt && exit 0; (trap 'sleep 0.5; touch cleaned.txt; exit 1' TERM; sleep 30 & wait) & wait"
cleanup() { rm -f cleaned.txt; limited cleanup.tsv >/dev/null 2>&1; [ -e cleaned.txt ] && echo "the child finished its cleanup"; }
t  "time limit: a child still cleaning up after its parent died gets the two seconds" 0 'the child finished its cleanup' cleanup
# A test that touches the terminal, run from one: in a background group of the same
# session it would be stopped, and the unmutated run has no limit to end that.
spec tty.tsv "calc.txt|price + tax|price - tax|stty -echo </dev/tty; stty echo </dev/tty; grep -q 'price + tax' calc.txt"
# Runs its arguments with a pseudo-terminal as the controlling terminal (script(1)'s
# flags differ between macOS and Linux). After 30 s it kills the run and says so.
cat >"$T/on-a-tty.py" <<'PY'
import glob, os, pty, select, signal, sys, time
pid, fd = pty.fork()
if pid == 0:
    os.execv(sys.argv[2], sys.argv[2:])
out, end = b"", time.time() + 30
while time.time() < end:
    if select.select([fd], [], [], 0.2)[0]:
        try:
            data = os.read(fd, 4096)
        except OSError:
            break
        if not data:
            break
        out += data
else:
    for f in glob.glob(sys.argv[1] + "/mutate.*/running.pgid"):
        os.killpg(int(open(f).read()), signal.SIGKILL)
    os.kill(pid, signal.SIGKILL)
    print("HUNG for 30 s")
    sys.exit(1)
sys.stdout.write(out.decode(errors="replace").replace("\r", ""))
sys.exit(os.waitpid(pid, 0)[1] >> 8)
PY
on_a_tty() { local wd; wd=$(mktemp -d "$T/tty.XXXXXX"); python3 -I "$T/on-a-tty.py" "$wd" "$mutate" tty.tsv "$wd"; }
# Under CI a missing python3 fails the case; locally it's skipped with a warning.
if command -v python3 >/dev/null || [ -n "${CI:-}" ]; then
	t  "time limit: a test that touches the terminal doesn't hang" 0 '\| killed \|' on_a_tty
else
	echo "  ⚠ skipped: the terminal case needs python3"
fi
# A process the test put in a session of its own survives the stop and keeps writing to
# the log: the row must still say timed out, not killed.
spec detached.tsv "calc.txt|price + tax|price - tax|grep -q 'price + tax' calc.txt && exit 0; perl -MPOSIX -MIO::Handle -e 'STDOUT->autoflush(1); POSIX::setsid(); for (1..1500) { print qq(late\\n); select(undef, undef, undef, 0.002) }' & sleep 30"
t  "time limit: a detached process writing after the stop doesn't hide the timeout" 0 '\| timed out \|' limited detached.tsv
# The run after the restores has the limit too: here it passes, fails, then hangs.
spec hangs_after.tsv "calc.txt|price + tax|price - tax|n=\$(cat count 2>/dev/null); echo x >>count; [ -z \"\$n\" ] && exit 0; [ \"\$n\" = x ] && exit 1; sleep 30"
hangs_after() { local rc; rm -f count; SECONDS=0; limited hangs_after.tsv; rc=$?; rm -f count; [ "$SECONDS" -lt 15 ] && echo "stopped in under 15 s"; return $rc; }
t  "time limit: the run after the restores has the limit too" 3 'after the restore, the time limit \(1 s\) stopped the test command' hangs_after
t  "time limit: …and is stopped by it"              3 'stopped in under 15 s' hangs_after
# A test that relies on Ctrl-C's signal: the shell it starts dies of INT only when INT
# isn't ignored, as a background command's would be. Every run must see the default.
spec sigint.tsv "calc.txt|price + tax|price - tax|sh -c 'kill -INT \$\$; exit 0' && exit 1; grep -q 'price + tax' calc.txt"
t  "time limit: test commands get INT at its default, in every run" 0 '\| killed \|' run sigint.tsv
# A perl that can't load what the wrapper needs: no limit (or a refusal, if one was asked
# for), never a baseline "failure" or every mutant looking killed.
broken_perl() { PERL5OPT=-MNo::Such::Module "$mutate" ok.tsv "$T/work"; }
t  "time limit: a perl that can't load what the wrapper needs: no limit, said so" 0 'Time limit per mutation: none \(the perl here can.t load what the time limit needs' broken_perl
broken_perl_asked() { PERL5OPT=-MNo::Such::Module MUTATE_TIMEOUT=5 "$mutate" ok.tsv "$T/work"; }
t  "time limit: …and with a limit asked for, refused up front" 2 'MUTATE_TIMEOUT=5 needs perl, but the perl here can.t load what the time limit needs' broken_perl_asked
t  "time limit: …which changed nothing"             0 'byte-identical'      intact
# And the wrapper's own failure (here: no bash for it to exec) is an error, not a kill.
mkdir -p "$T/nobash"
for tool in perl cat cp cmp grep mkdir mktemp rm sed tail; do ln -s "$(type -P "$tool")" "$T/nobash/$tool"; done
nobash() { PATH="$T/nobash" "$(type -P bash)" "$mutate" ok.tsv "$T/work"; }
t  "time limit: a wrapper that can't start the test is an error, exit 2" 2 'couldn.t run a test command under its time limit: mutate\.sh: wrapper: exec failed.*Nothing was changed' nobash
t  "time limit: …which changed nothing either"      0 'byte-identical'      intact
# A second signal during the cleanup (a second Ctrl-C; a closed terminal's two HUPs)
# must not skip the restore. The test ignores TERM, so stopping it takes 2 s.
spec deaf.tsv "calc.txt|price + tax|price - tax|trap '' TERM; grep -q 'price + tax' calc.txt && exit 0; sleep 30"
twice() {
	local pid rc n=0 wd; wd=$(mktemp -d "$T/mid.XXXXXX")
	perl -e '$SIG{HUP} = $SIG{TERM} = "DEFAULT"; exec @ARGV' "$mutate" deaf.tsv "$wd" >/dev/null 2>&1 & pid=$!
	while ! ls "$wd"/mutate.*/run-0.log >/dev/null 2>&1 && [ $n -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
	[ $n -lt 100 ] && echo "the mutation's test started"
	sleep 0.5; kill -TERM "$pid"; sleep 0.5; kill -HUP "$pid"; wait "$pid"; rc=$?
	cmp -s calc.txt calc.orig && echo "source is byte-identical"
	rm -rf "$wd"; return "$rc"
}
t  "time limit: a second signal during the cleanup still restores" 130 'byte-identical' twice
t  "time limit: …a signal sent during the mutation's own test" 130 "the mutation's test started" twice
# TERM ignored when mutate.sh started: a HUP must still stop the test at once, since
# mutate.sh stops its wrapper with TERM.
# (Its test hangs for 30 s: hang.tsv's ends by itself within the case's 5 s.)
spec long.tsv "calc.txt|price + tax|price - tax|grep -q 'price + tax' calc.txt && exit 0; sleep 30"
term_ignored() {
	local pid rc n=0 wd; wd=$(mktemp -d "$T/mid.XXXXXX")
	perl -e '$SIG{TERM} = "IGNORE"; $SIG{HUP} = "DEFAULT"; exec @ARGV' "$mutate" long.tsv "$wd" >/dev/null 2>&1 & pid=$!
	while ! ls "$wd"/mutate.*/run-0.log >/dev/null 2>&1 && [ $n -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
	sleep 0.5; SECONDS=0; kill -HUP "$pid"; wait "$pid"; rc=$?
	[ "$SECONDS" -le 5 ] && echo "stopped in under 5 s"
	rm -rf "$wd"; return "$rc"
}
t  "time limit: with TERM ignored from the start, a HUP still stops the test" 130 'stopped in under 5 s' term_ignored
# Under nohup, HUP is ignored from the start: a hangup must leave the test running,
# not stop it and count the stop as a kill.
# Each run takes 2 s, so the HUP at 3 s lands during the mutation's.
spec slowsurvive.tsv "calc.txt|limit = 10|limit = 11|sleep 2; grep -q 'price + tax' calc.txt"
nohup_hup() {
	local pid rc
	perl -e '$SIG{HUP} = "IGNORE"; setpgrp(0, 0); exec @ARGV' "$mutate" slowsurvive.tsv "$T/work" >"$T/nohup.out" 2>&1 & pid=$!
	sleep 3; kill -HUP -- "-$pid" 2>/dev/null; wait "$pid"; rc=$?; cat "$T/nohup.out"; return $rc
}
t  "time limit: a HUP ignored from the start (nohup) doesn't make a kill" 1 '\| SURVIVED \|' nohup_hup
# Test commands read nothing from the caller: with stdin from /dev/null, read fails at once.
spec stdin.tsv "calc.txt|price + tax|price - tax|! read -r x && grep -q 'price + tax' calc.txt"
piped() { printf 'something on stdin\n' | "$mutate" stdin.tsv "$T/work"; }
t  "test commands get stdin from /dev/null"         0 '\| killed \|'         piped
piped_nolimit() { printf 'something on stdin\n' | MUTATE_TIMEOUT=0 "$mutate" stdin.tsv "$T/work"; }
t  "test commands get stdin from /dev/null with no limit too" 0 '\| killed \|' piped_nolimit

# --- the spec's edge cases ------------------------------------------------------------------
spec delete.tsv "calc.txt|limit = 10||grep -q 'limit = 10' calc.txt"
t  "an empty new text deletes the old text"         0 '`limit = 10` → `` \| killed' run delete.tsv
printf 'calc.txt\ta | b\ta & b\tgrep -q "a | b" calc.txt\n' >pipe.tsv
t  "a | in the text can't split the table row"      0 '`a \\\| b` → `a & b` \| killed' run pipe.tsv
t  "…and & in the new text is literal"              0 'byte-identical'      intact
default_dir() { TMPDIR=$T/tmp "$mutate" ok.tsv; }
mkdir -p "$T/tmp"
t  "without a work dir, one is made under TMPDIR"   0 "Work dir \(backups and logs\): $T/tmp/mutate\." default_dir

# --- picking one of several identical lines (the 5th field) --------------------------------
printf 'x = 1\ny = 2\nx = 1\n' >dup.txt; cp dup.txt dup.orig
dup_intact() { cmp -s dup.txt dup.orig && echo "dup.txt is byte-identical"; }
# Only a change to line 3 fails this test, so mutating the wrong match survives. (No
# "|" in a test command: the spec helper turns those into TABs.)
third="test \"\$(sed -n 3p dup.txt)\" = 'x = 1'"
spec nth.tsv "dup.txt|x = 1|x = 9|$third|2"
t  "the 5th field picks that match"                 0 '\| 1 \| `dup.txt` \| `x = 1` → `x = 9` \(match 2\) \| killed \|' run nth.tsv
t  "…and the source is restored exactly"            0 'byte-identical'      dup_intact
# The test command appends what it sees, so the mutated file can be compared exactly:
# the unmutated run, the mutated one, then the run on the restored code.
spec seen.tsv "dup.txt|x = 1|x = 9|cat dup.txt >>seen.txt; $third|2"
seen_exact() {
	rm -f seen.txt; run seen.tsv >/dev/null 2>&1
	{ cat dup.orig; printf 'x = 1\ny = 2\nx = 9\n'; cat dup.orig; } >seen.want
	cmp -s seen.txt seen.want && echo "the test saw exactly the 2nd match changed"
}
t  "…and changes exactly that match, nothing around it" 0 'exactly the 2nd match' seen_exact
first="test \"\$(sed -n 1p dup.txt)\" = 'x = 1'"
spec first.tsv "dup.txt|x = 1|x = 9|$first|1"
t  "match 1 is the first from the top"              0 '\(match 1\) \| killed \|' run first.tsv
spec once1.tsv "calc.txt|price + tax|price - tax|$has_plus|1"
t  "match 1 of text that occurs once is fine"       0 '\| killed \|'      run once1.tsv
spec over.tsv "dup.txt|x = 1|x = 9|$always|3"
t  "a match number past the last match"             2 'line 1: old text occurs 2 times in dup.txt; there is no match 3' run over.tsv
spec zero.tsv "dup.txt|x = 1|x = 9|$always|0"
t  "a match number of 0"                            2 'line 1: match number must be a whole number from 1: 0' run zero.tsv
spec word.tsv "dup.txt|x = 1|x = 9|$always|two"
t  "a match number that isn't a number"             2 'line 1: match number must be a whole number from 1: two' run word.tsv
spec absent.tsv "dup.txt|z = 1|x = 9|$always|1"
t  "with a match number, missing text is still refused" 2 'line 1: old text not found in dup.txt' run absent.tsv
t  "…none of which touched the source"              0 'byte-identical'      dup_intact

# --- the TSV summary --------------------------------------------------------------------------
# Read the path the run printed, not "the first summary.tsv": work dirs pile up in $T/work.
# Returns the run's exit code, not cat's.
summary_of() {
	local out rc f
	out=$(run "$1" 2>&1); rc=$?
	f=$(sed -n 's/^Summary (TSV): //p' <<<"$out")
	[ -n "$f" ] && cat "$f"
	return $rc
}
t  "the summary has a header row"                   0 "^#"$'\t'"file"$'\t'"result"$'\t'"log\$"  summary_of mixed_ok.tsv
t  "…and a row per mutation, tab-separated"         0 "^3"$'\t'"calc.txt"$'\t'"killed"$'\t'"$T/work/mutate\.[^/]+/run-2\.log\$" summary_of mixed_ok.tsv
# A test command that rewrites the file (a formatter, codegen) after the spec was checked.
spec rewrites.tsv "calc.txt|price + tax|price - tax|printf 'total = price+tax\\n' >calc.txt"
rewritten() { "$mutate" rewrites.tsv "$T/work"; local rc=$?; src; return $rc; }
t  "a file a test command rewrote isn't mutated: exit 2" 2 'calc.txt changed after the spec was checked .*mutation 1 wasn.t applied' rewritten
early_summary() { local rc; summary_of rewrites.tsv; rc=$?; src; return $rc; }
t  "…and the summary path is printed before it stops" 2 "^#"$'\t'"file"$'\t'"result"$'\t'"log\$" early_summary
t  "a run that exits 1 still writes the summary"    1 "^1"$'\t'"calc.txt"$'\t'"SURVIVED"$'\t'  summary_of survive.tsv

# --- a bad spec changes nothing (exit 2) ------------------------------------------------------
spec fields.tsv "calc.txt|price + tax|$has_plus"
t  "too few fields"                                 2 'line 1: expected 4 or 5 TAB-separated fields' run fields.tsv
spec sixfields.tsv "calc.txt|price + tax|price - tax|$has_plus|1|extra"
t  "too many fields"                                2 'line 1: expected 4 or 5 TAB-separated fields' run sixfields.tsv
spec nofile.tsv "nope.txt|a|b|$always"
t  "a file that doesn't exist"                      2 'line 1: no such file: nope.txt' run nofile.tsv
spec notfound.tsv "calc.txt|price \* tax|x|$always"
t  "old text that isn't in the file"                2 'line 1: old text not found in calc.txt' run notfound.tsv
spec twice.tsv "calc.txt| = |x|$always"
t  "old text that occurs more than once"            2 'occurs more than once in calc.txt .*5th field' run twice.tsv
spec emptyold.tsv "calc.txt||x|$always"
t  "an empty old text"                              2 'old text is empty'    run emptyold.tsv
spec second.tsv "calc.txt|price + tax|price - tax|$has_plus" "calc.txt|missing text|x|$always"
t  "one bad line rejects the whole spec"            2 'spec rejected; nothing was changed' run second.tsv
printf '# only a comment\n\n' >none.tsv
t  "a spec with no mutations"                       2 'spec has no mutations' run none.tsv
spec baseline.tsv "calc.txt|price + tax|price - tax|grep -q 'no such text' calc.txt"
t  "a test that fails before any mutation"          2 'fails on the unmutated code' run baseline.tsv
t  "…none of which touched the source"              0 'byte-identical'      intact
t  "no arguments"                                   2 'usage'                "$mutate"
t  "a spec file that doesn't exist"                 2 'usage'                "$mutate" "$T/none-such.tsv"

done_testing
