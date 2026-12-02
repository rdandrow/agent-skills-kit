#!/usr/bin/env bash
# shellcheck disable=SC2016  # patterns here hold literal backticks
# Cases for plugins/kit-testing/skills/review-tests/mutate.sh. The "code" is a text
# file and the "tests" are grep commands, so each case controls exactly why a test
# passes or fails.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
mutate=$KIT/plugins/kit-testing/skills/review-tests/mutate.sh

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
t  "a kill whose log is a syntax error is doubtful" 1 '\| killed\? \|'      run doubtful.tsv
t  "…with a line saying why"                        1 'the test may not have run' run doubtful.tsv
t  "…and the source is restored exactly"            0 'byte-identical'      intact
spec mixed.tsv "calc.txt|price + tax|price - tax|$has_plus" "calc.txt|limit = 10|limit = 11|$has_plus" "# a comment" "" "calc.txt|tax|vat|$has_plus"
t  "rows are numbered; comments and blanks skipped" 1 '\| 3 \| `calc.txt` \| `tax` → `vat` \| killed \|' run mixed.tsv
t  "any survivor makes the run exit 1"              1 '\| 2 \| .* SURVIVED' run mixed.tsv
t  "every run warns that build output is stale"     0 'Build output on disk now comes from the last mutation' run ok.tsv

# --- the spec's edge cases ------------------------------------------------------------------
spec delete.tsv "calc.txt|limit = 10||grep -q 'limit = 10' calc.txt"
t  "an empty new text deletes the old text"         0 '`limit = 10` → `` \| killed' run delete.tsv
printf 'calc.txt\ta | b\ta & b\tgrep -q "a | b" calc.txt\n' >pipe.tsv
t  "a | in the text can't split the table row"      0 '`a \\\| b` → `a & b` \| killed' run pipe.tsv
t  "…and & in the new text is literal"              0 'byte-identical'      intact
default_dir() { TMPDIR=$T/tmp "$mutate" ok.tsv; }
mkdir -p "$T/tmp"
t  "without a work dir, one is made under TMPDIR"   0 "Work dir \(backups and logs\): $T/tmp/mutate\." default_dir

# --- a bad spec changes nothing (exit 2) ------------------------------------------------------
spec fields.tsv "calc.txt|price + tax|$has_plus"
t  "too few fields"                                 2 'line 1: expected 4 TAB-separated fields' run fields.tsv
spec nofile.tsv "nope.txt|a|b|$always"
t  "a file that doesn't exist"                      2 'line 1: no such file: nope.txt' run nofile.tsv
spec notfound.tsv "calc.txt|price \* tax|x|$always"
t  "old text that isn't in the file"                2 'line 1: old text not found in calc.txt' run notfound.tsv
spec twice.tsv "calc.txt| = |x|$always"
t  "old text that occurs more than once"            2 'occurs more than once' run twice.tsv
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
