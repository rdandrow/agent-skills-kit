#!/usr/bin/env bash
# Cases for scripts/tests/run.sh and the case filter in lib.sh, against a scratch copy
# of the two with small test files of their own: a case here must not change when a
# real test file gains or renames a case.
# shellcheck disable=SC2016  # the test files written below hold literal $ signs
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
k=$T/k
mkdir -p "$k/scripts/tests"
cp "$KIT/scripts/tests/run.sh" "$KIT/scripts/tests/lib.sh" "$k/scripts/tests/" || exit 2
: >"$k/scripts/check.sh"   # lib.sh takes a directory with one for a kit checkout
cat >"$k/scripts/tests/tiny.test.sh" <<'TEST'
#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
t  "alpha one"   0 '^a$' echo a
two() { echo ran >>"$MARK"; echo two; }
t  "alpha two"   0 '^two$' two
t  "beta"        0 '^b$' echo b
tn "gamma fails" 0 'x'   echo x
done_testing
TEST
cat >"$k/scripts/tests/other.test.sh" <<'TEST'
#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
t "delta" 0 '^d$' echo d
done_testing
TEST
export MARK=$T/mark
# The copy's own lib.sh decides what $KIT is: an inherited KIT_ROOT or filter stays out.
run() { rm -f "$MARK"; env -u KIT_ROOT -u KIT_TEST_CASE "$k/scripts/tests/run.sh" "$@"; }
marked() { [ -e "$MARK" ] && echo "its command ran" || echo "its command never ran"; }

t  "no filter: every case runs, and a failing one fails the run" 1 '^  ✘ 1 of 4 cases failed$' run tiny
t  "…a file's name narrows the run to it"          0 '^  ✔ 1 cases$'     run other
cp "$k/scripts/tests/other.test.sh" "$k/scripts/tests/other-more.test.sh"
names() { run "$@" | grep -v '^ ' | tr '\n' ' '; }
t  "a file named exactly that is the only one run"  0 '^other $'          names other
t  "…a part of a name takes every file that has it" 0 '^other-more other $' names othe
rm "$k/scripts/tests/other-more.test.sh"
t  "--case runs the cases whose names match"        0 "^  ✔ 2 cases \\(2 skipped by --case 'alpha\\*'\\)\$" run tiny --case 'alpha*'
tn "…and not the failing one it skipped"            0 'gamma'             run tiny --case 'alpha*'
run tiny --case 'beta' >/dev/null 2>&1
t  "a skipped case's command never runs"            0 '^its command never ran$' marked
run tiny --case 'alpha two' >/dev/null 2>&1
t  "…a matched one's does"                          0 '^its command ran$' marked
t  "a matched case that fails still fails the run"  1 "^  ✘ 1 of 1 cases failed \\(3 skipped by --case 'gamma\\*'\\)\$" run tiny --case 'gamma*'
t  "a pattern no case matches: exit 2, nothing was tested" 2 "^✘ no case matches --case 'nope\\*' in the 1 file\\(s\\) run: nothing was tested\$" run tiny --case 'nope*'
t  "the pattern takes the whole name, not a part of it" 2 "no case matches --case 'alpha'" run tiny --case alpha
t  "--case alone covers every file: one with no match says so" 0 "^  · \\(no case matches --case 'delta': 4 skipped\\)\$" run --case delta
t  "…and the file that has one passes the run"      0 "^  ✔ 1 cases \\(0 skipped by --case 'delta'\\)\$" run --case delta
t  "--case with no pattern"                         2 "run\\.sh: --case needs a pattern" run tiny --case
t  "--case with an empty pattern"                   2 "run\\.sh: --case needs a pattern" run tiny --case ''
t  "an unknown flag"                                2 '^usage: run\.sh'   run --nope
t  "two file names"                                 2 '^usage: run\.sh'   run tiny other
exported() { rm -f "$MARK"; env -u KIT_ROOT KIT_TEST_CASE=beta "$k/scripts/tests/run.sh" other; }
t  "a filter left in the environment is dropped: only the flag sets one" 0 '^  ✔ 1 cases$' exported
t  "a name no file matches"                         2 "no test file matches 'zz'" run zz
# A file that skips itself (a tool it needs is missing) ran no case: not a match.
printf '#!/usr/bin/env bash\necho "  ⚠ skipped: these cases need a tool"\nexit 0\n' >"$k/scripts/tests/skips.test.sh"
t  "a file that skips itself doesn't count as a match for the pattern" 2 "^✘ no case matches --case 'nope\\*' in the 3 file\\(s\\) run: nothing was tested\$" run --case 'nope*'
rm "$k/scripts/tests/skips.test.sh"
printf '#!/usr/bin/env bash\nexit 7\n' >"$k/scripts/tests/broken.test.sh"
t  "a file that can't run: exit 2, named"           2 "✘ broken couldn.t run \\(exit 7\\)" run broken
t  "…and under a filter it isn't taken for a match"  2 "✘ broken couldn.t run \\(exit 7\\)" run broken --case 'x*'
t  "…nor is the pattern blamed: the file stopped before its cases" 2 "^✘ no case ran under --case 'x\\*': a file couldn.t run \\(above\\), so nothing was tested\$" run broken --case 'x*'
tn "…in those words only"                           2 'no case matches --case' run broken --case 'x*'

done_testing
