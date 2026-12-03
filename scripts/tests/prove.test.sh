#!/usr/bin/env bash
# Cases for scripts/tests/prove.sh. Each mutation targets scripts/scan-terms.sh, whose
# tests take a second, and runs them in prove.sh's throwaway copy. Each scenario runs
# prove.sh once; the cases read its saved output.
# shellcheck disable=SC2016  # patterns here hold literal backticks
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
prove=$KIT/scripts/tests/prove.sh
tests='scripts/tests/run.sh scan-terms'
spec() { local f=$1; shift; printf '%s\n' "$@" | tr '|' '\t' >"$T/$f"; }
# scenario <name> <prove.sh args...>: run once, keep the output and exit code.
scenario() { local name=$1; shift; "$prove" "$@" >"$T/$name.out" 2>&1; echo $? >"$T/$name.rc"; }
out() { cat "$T/$1.out"; return "$(cat "$T/$1.rc")"; }

# A real break (case-sensitive matching) that the scan-terms cases catch.
spec caught.tsv "scripts/scan-terms.sh|grep -aHniwF|grep -aHnwF|$tests"
# A comment change no case can notice.
spec survives.tsv "scripts/scan-terms.sh|# Scan files (or stdin)|# Scan files or stdin|$tests"
spec missing.tsv "scripts/scan-terms.sh|text that is not in the file|x|$tests"
scenario caught "$T/caught.tsv"
scenario survives "$T/survives.tsv"
scenario missing "$T/missing.tsv"
scenario kept "$T/caught.tsv" --keep

t  "a break the tests catch is killed"              0 '\| killed \|'      out caught
t  "…and the copy is named"                         0 '^Copy: /'          out caught
removed() { d=$(sed -n 's/^Copy: //p' "$T/caught.out"); [ -n "$d" ] && [ ! -e "$d" ] && echo removed; }
t  "…and removed afterwards"                        0 '^removed$'         removed
t  "a break no case notices SURVIVED, exit 1"       1 '\| SURVIVED \|'    out survives
t  "old text that isn't there stops it, exit 2"     2 'old text not found' out missing
t  "…so nothing in the real repo was touched"       0 '^$'                git -C "$KIT" status --short -- scripts/scan-terms.sh
kept() { d=$(sed -n 's/^Copy: \(.*\) (kept)$/\1/p' "$T/kept.out"); [ -n "$d" ] && [ -d "$d" ] && echo "kept: yes"; rm -rf "$d"; }
t  "--keep leaves the copy in place"                0 'kept: yes'         kept
t  "no spec"                                        2 'usage'             "$prove"
t  "a spec file that doesn't exist"                 2 'no spec file'      "$prove" "$T/none.tsv"
t  "an unknown flag"                                2 'usage'             "$prove" "$T/caught.tsv" --nope

done_testing
