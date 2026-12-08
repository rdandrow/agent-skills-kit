#!/usr/bin/env bash
# Cases for plugins/kit-dev/skills/project-profile/check-profile.sh, against throwaway
# repos whose profiles are edited copies of the real template. The script under test
# compares with the template next to it, so the copy of it used here sits in a scratch
# plugin directory with a template the cases control.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
src=$KIT/plugins/kit-dev/skills/project-profile
mkdir -p "$T/plugin" "$T/repo/.claude" "$T/repo/sub"
cp "$src/check-profile.sh" "$src/template.md" "$src/kit-candidates-template.md" "$T/plugin/" || exit 2
plug=$(cd "$T/plugin" && pwd)   # as the script spells its own directory
script=$plug/check-profile.sh
git init -q -b main "$T/repo"
repo=$(cd "$T/repo" && pwd -P)
prof=$repo/.claude/project-profile.md
cand=$repo/.claude/kit-candidates.md
cd "$repo" || exit 2
check() { "$script" "$@"; }
# without <ERE>: the template, minus the lines that match.
without() { grep -Ev "$1" "$T/plugin/template.md"; }
if ! grep -q '^- \*\*Scoped runs:\*\*' "$T/plugin/template.md" || ! grep -q '^## Browser$' "$T/plugin/template.md"; then
	echo "  ✘ fixture: the template no longer has Test → Scoped runs or ## Browser; update these cases"; exit 2
fi

# --- a profile that matches ----------------------------------------------------------------------
cp "$T/plugin/template.md" "$prof"
t  "a profile with every heading and line passes"   0 '^✔ the profile has every heading and line the template has$' check
t  "…and names the two files it compared"           0 "^Profile:  $prof\$" check
t  "…the template next to the script"               0 "^Template: $plug/template\\.md\$" check
in_sub() { (cd "$repo/sub" && "$script"); }
t  "it finds the profile from a subdirectory"       0 "^Profile:  $prof\$" in_sub
t  "the kit's own profile has every line of the kit's template" 0 '^✔ the profile has' "$src/check-profile.sh" "$KIT/.claude/project-profile.md"

# --- what's missing ---------------------------------------------------------------------------------
without '^- \*\*Scoped runs:\*\*' >"$prof"
t  "a line the template has and the profile lacks"  1 '^  missing: Test → Scoped runs$' check
t  "…with what to do"                               1 '^Add each missing heading or line from the template' check
tn "…and nothing else is called missing"            1 'missing: Test → (Baseline|Unit)' check
awk '/^## Browser$/ { skip = 1; next } /^## / { skip = 0 } !skip' "$T/plugin/template.md" >"$prof"
t  "a whole section: its heading is missing"        1 '^  missing: Browser$' check
t  "…and each of its lines"                         1 '^  missing: Browser → Harness$' check
# A label inside a comment block isn't a line of the profile.
{ without '^- \*\*Scoped runs:\*\*'; printf '<!--\nAn example, three lines into the block:\n\n- **Scoped runs:** inside a comment\n-->\n'; } >"$prof"
t  "a line that exists only inside a comment block is still missing" 1 '^  missing: Test → Scoped runs$' check
tn "…and isn't read as a line of the section the comment sits in" 1 'extra: .*Scoped runs' check
# A label with an inline hint counts: that is how the template writes every line.
cp "$T/plugin/template.md" "$prof"
t  "a line whose value is still the template's inline hint counts as there" 0 '^✔ the profile has' check

# The order of sections is the repo's business.
{ awk '/^## Browser$/ { skip = 1; next } /^## / { skip = 0 } !skip' "$T/plugin/template.md"; awk '/^## Browser$/ { keep = 1 } keep && /^## / && !/^## Browser$/ { keep = 0 } keep' "$T/plugin/template.md"; } >"$prof"
t  "a profile with its sections in another order passes" 0 '^✔ the profile has' check
grep -q '^## Browser$' "$prof" || { echo "  ✘ fixture: the reordered profile lost its Browser section"; exit 2; }

# --- what the template doesn't have --------------------------------------------------------------------
{ cat "$T/plugin/template.md"; printf '\n## Deploys\n\n- **Window:** Tuesdays\n'; } >"$prof"
t  "a heading of the repo's own is listed as extra" 0 '^  extra:   Deploys$' check
t  "…with its line"                                 0 '^  extra:   Deploys → Window$' check
t  "…explained"                                     0 'not in the template, so no kit skill reads it' check
t  "…and doesn't fail the check"                    0 '^✔ the profile has every heading and line the template has$' check

# --- the old Kit candidates section, and the candidates file's comment ------------------------------------
{ cat "$T/plugin/template.md"; printf '\n## Kit candidates\n\n- 2026-01-01 (new): a lesson.\n'; } >"$prof"
t  "a profile that still has the Kit candidates section: a move, exit 1" 1 '^  move:    the "## Kit candidates" section, to kit-candidates\.md next to the profile' check
t  "…with the kit-dev version the move needs first" 1 "Only once this repo.s kit-dev is 1\\.0\\.0 or later: an older wrap-up puts the section back\$" check
tn "…not an extra heading"                          1 'extra:   Kit candidates' check
{ cat "$T/plugin/template.md"; printf '\n<!--\nAn old example:\n## Kit candidates\n-->\n'; } >"$prof"
t  "a Kit candidates heading inside a comment block is no section to move" 0 '^✔ the profile has' check
cp "$T/plugin/template.md" "$prof"
cp "$T/plugin/kit-candidates-template.md" "$cand"
t  "a candidates file with the template's comment passes" 0 '^✔ the profile has' check
printf '# Kit candidates\n\n<!-- an older wording -->\n\nnone yet\n' >"$cand"
t  "a candidates file whose format comment differs" 1 "^  comment: kit-candidates\\.md.s format comment isn.t the one in $plug/kit-candidates-template\\.md\\. If this repo.s kit-dev is up to date, replace it with that one; if not, update first\$" check
rm -f "$cand"

# --- another file, and --list ------------------------------------------------------------------------------
without '^- \*\*Scoped runs:\*\*' >"$T/elsewhere.md"
t  "a profile named as an argument"                 1 "^Profile:  $T/elsewhere\\.md\$" check "$T/elsewhere.md"
printf '## Two  \n\nprose\n\n## One\n\n- **B:** <!-- hint -->\n- **A:** x\n\n<!--\n## Hidden\n-->\n' >"$T/list.md"
listed() { local out; out=$("$script" --list "$T/list.md") || return; printf '%s\n' "$out" | tr '\n' '|'; }
t  "--list: headings and labels, sorted, and nothing else" 0 '^One\|One → A\|One → B\|Two\|$' listed

# --- when it can't run ----------------------------------------------------------------------------------------
rm -f "$prof"
t  "no profile: exit 2, pointing at the skill"      2 "no profile at $prof\\. Create it with the project-profile skill" check
outside() { (cd "$T" && "$script"); }
t  "outside a git repo with no argument: exit 2"    2 'run it inside a git repo, or name the profile' outside
t  "--list with no file"                            2 'usage: check-profile\.sh' check --list
t  "--list of a file that isn't there"              2 'no such file' check --list "$T/nope.md"
t  "an unknown flag"                                2 'usage: check-profile\.sh' check --nope
t  "two arguments"                                  2 'usage: check-profile\.sh' check a b
mkdir -p "$T/empty"; cp "$src/check-profile.sh" "$T/empty/"; printf 'No headings here.\n' >"$T/empty/template.md"
t  "a template with no headings: exit 2, not a pass" 2 'the template has no headings' "$T/empty/check-profile.sh" "$T/elsewhere.md"
unreadable() { "$script" --list "$T/no-read.md"; }
printf '## One\n' >"$T/no-read.md"; chmod 000 "$T/no-read.md"
if [ ! -r "$T/no-read.md" ]; then t "--list of a file it can't read: exit 2" 2 '' unreadable; fi   # root reads anything
chmod 644 "$T/no-read.md"
mkdir -p "$T/bare"; cp "$src/check-profile.sh" "$T/bare/"
t  "no template next to the script: exit 2"         2 'no template next to this script' "$T/bare/check-profile.sh" "$T/elsewhere.md"

done_testing
