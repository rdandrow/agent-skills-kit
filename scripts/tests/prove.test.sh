#!/usr/bin/env bash
# Cases for scripts/tests/prove.sh. Each break targets scripts/scan-terms.sh, whose
# tests take a second, and runs them in prove.sh's throwaway copy. The scenarios run
# side by side, once each; the cases read their saved output.
# shellcheck disable=SC2016  # patterns here hold literal backticks
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
prove=$KIT/scripts/tests/prove.sh
tests='scripts/tests/run.sh scan-terms'
spec() { local f=$1; shift; printf '%s\n' "$@" | tr '|' '\t' >"$T/$f"; }
# scenario <name> <prove.sh args...>: run once in the background, keep output and code.
scenario() { local name=$1; shift; { "$prove" "$@" >"$T/$name.out" 2>&1; echo $? >"$T/$name.rc"; } & }
out() { cat "$T/$1.out"; return "$(cat "$T/$1.rc")"; }
sum() { cksum <"$KIT/scripts/scan-terms.sh"; }

# A real break (case-sensitive matching) that the scan-terms cases catch.
spec caught.tsv "scripts/scan-terms.sh|grep -aHniwF|grep -aHnwF|$tests"
# A comment change no case can notice.
spec survives.tsv "scripts/scan-terms.sh|# Scan files (or stdin)|# Scan files or stdin|$tests"
spec missing.tsv "scripts/scan-terms.sh|text that is not in the file|x|$tests"
spec absolute.tsv "$KIT/scripts/scan-terms.sh|grep -aHniwF|grep -aHnwF|$tests"
spec parent.tsv "../elsewhere/scan-terms.sh|a|b|$tests"
before=$(sum)
scenario caught "$T/caught.tsv"
# An exported KIT_ROOT pointing at the real checkout must not redirect the tests.
KIT_ROOT=$KIT scenario rooted "$T/caught.tsv"
scenario survives "$T/survives.tsv" --keep
scenario missing "$T/missing.tsv"
wait

t  "a break the tests catch is killed"              0 '\| killed \|'      out caught
t  "…even with KIT_ROOT exported to the real repo"  0 '\| killed \|'      out rooted
t  "…and the copy is named"                         0 '^Copy: /'          out caught
removed() { d=$(sed -n 's/^Copy: //p' "$T/caught.out"); [ -n "$d" ] && [ ! -e "$d" ] && echo removed; }
t  "…and removed afterwards"                        0 '^removed$'         removed
logs() { l=$(grep -o '/[^ ]*/run-0\.log' "$T/caught.out" | head -1); [ -n "$l" ] && [ -f "$l" ] && echo "log kept"; }
t  "…while the logs the table names are kept"       0 'log kept'          logs
t  "a break no case notices SURVIVED, exit 1"       1 '\| SURVIVED \|'    out survives
kept() { d=$(sed -n 's/^Copy: \(.*\) (kept)$/\1/p' "$T/survives.out"); [ -n "$d" ] && [ -d "$d" ] && echo "kept: yes"; rm -rf "$d"; }
t  "--keep leaves the copy in place"                0 'kept: yes'         kept
t  "old text that isn't there stops it, exit 2"     2 'old text not found' out missing
same() { [ "$(sum)" = "$before" ] && echo "unchanged"; }
t  "…and the real file was never touched"           0 '^unchanged$'       same
t  "an absolute path in the spec is refused"        2 'must be a path inside the repo' "$prove" "$T/absolute.tsv"
t  "a path with .. in the spec is refused"          2 'must be a path inside the repo' "$prove" "$T/parent.tsv"
t  "no spec"                                        2 'usage'             "$prove"
t  "a spec file that doesn't exist"                 2 'no spec file'      "$prove" "$T/none.tsv"
t  "an unknown flag"                                2 'usage'             "$prove" "$T/caught.tsv" --nope
# prove.sh leaves mutate.sh's log directories behind on purpose; remove this test's.
for f in "$T"/*.out; do d=$(grep -o "${TMPDIR:-/tmp}[^ ]*/kit-prove-logs\.[A-Za-z0-9]*" "$f" | head -1); [ -z "$d" ] || rm -rf "$d"; done

done_testing
