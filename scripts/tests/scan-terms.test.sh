#!/usr/bin/env bash
# Cases for scripts/scan-terms.sh. The terms are made up; the real list is never read.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
scan=$KIT/scripts/scan-terms.sh

# A term list with every line form the script documents.
cat >"$T/terms" <<'TERMS'
# a comment line: none of these words is a term
acme-shop  # an inline comment, the case a hand-typed grep -f misses

   padded-term
Blue Harbor
TERMS
export FORBIDDEN_TERMS_FILE=$T/terms

w() { printf '%s\n' "$2" >"$T/$1"; }   # w <file> <text>
w clean.md "Nothing to see here."
w hit.md "We fixed it in acme-shop last week."
w upper.md "ACME-SHOP is loud."
w longer.md "acme-shopping and macme-shop are other words."
w comment.md "a comment line, an inline comment"
w padded.md "see padded-term here"
w phrase.md "the blue harbor project"
printf 'bin\0ary acme-shop\n' >"$T/binary.dat"

# --- files ---------------------------------------------------------------------------
t  "a clean file passes, silently"              0 ''                    "$scan" "$T/clean.md"
tn "a clean file prints nothing"                0 '.'                   "$scan" "$T/clean.md"
t  "a term is found, with file and line"        1 'hit\.md:1:.*acme-shop' "$scan" "$T/hit.md"
t  "a find says what to do"                     1 'forbidden term found' "$scan" "$T/hit.md"
t  "matching ignores case"                      1 'upper\.md:1:'        "$scan" "$T/upper.md"
t  "matching is whole-word"                     0 ''                    "$scan" "$T/longer.md"
t  "a term with an inline comment still matches" 1 'acme-shop'          "$scan" "$T/hit.md"
t  "comment text is never a term"               0 ''                    "$scan" "$T/comment.md"
t  "surrounding whitespace is trimmed"          1 'padded-term'         "$scan" "$T/padded.md"
t  "a term of several words matches"            1 'blue harbor'         "$scan" "$T/phrase.md"
t  "a file git would call binary is scanned as text" 1 'acme-shop'      "$scan" "$T/binary.dat"
t  "with several files, the one that matches is named" 1 'hit\.md:1:'   "$scan" "$T/clean.md" "$T/hit.md"
tn "…and the clean one is not"                  1 'clean\.md'           "$scan" "$T/clean.md" "$T/hit.md"
t  "a file that can't be read stops the scan"   2 "can't read"          "$scan" "$T/clean.md" "$T/no-such-file"

# --- stdin ---------------------------------------------------------------------------
stdin() { local text=$1; shift; printf '%s\n' "$text" | "$scan" "$@"; }
t  "stdin: clean text passes"                   0 ''                    stdin "all good" -
t  "stdin: a term is found"                     1 '^\(stdin\):1:.*acme-shop' stdin "ship acme-shop" -
t  "stdin: --label names the source"            1 '^PR title:1:'        stdin "ship acme-shop" - --label "PR title"
t  "stdin: the line number is the input's"      1 ':2:'                 stdin "$(printf 'fine\nacme-shop')" -
t  "stdin: matching is whole-word too"          0 ''                    stdin "acme-shopping and macme-shop" -
t  "stdin: matching ignores case too"           1 'ACME-SHOP'           stdin "ACME-SHOP" -
t  "stdin can't be combined with files"         2 "can't be combined"   stdin "x" - "$T/clean.md"

# --- arguments and the terms file ----------------------------------------------------
t  "no arguments is a usage error"              2 'usage'               "$scan"
t  "--label needs a value"                      2 'needs a value'       "$scan" - --label
t  "--terms-path prints the file in use"        0 "^$T/terms\$"         "$scan" --terms-path
missing() { FORBIDDEN_TERMS_FILE=$T/nope "$scan" "$T/hit.md"; }
t  "a missing terms file is an error, not a pass" 2 'no .*nope'         missing
printf '# only a comment\n\n   \n' >"$T/empty-terms"
empty() { FORBIDDEN_TERMS_FILE=$T/empty-terms "$scan" "$T/hit.md"; }
t  "a terms file with no terms is an error"     2 'has no terms'        empty
printf 'last-line-term' >"$T/no-newline-terms"   # no trailing newline
w lastline.md "uses last-line-term"
nonl() { FORBIDDEN_TERMS_FILE=$T/no-newline-terms "$scan" "$T/lastline.md"; }
t  "a last line without a newline still counts" 1 'last-line-term'      nonl

# --- where the terms file is looked for (no FORBIDDEN_TERMS_FILE) ---------------------
# A clone with a copy of the script, and a linked worktree of it: both must point at
# the MAIN clone's .forbidden-terms, since the file is gitignored and worktrees have
# no copy.
repo=$T/clone
git init -q "$repo" && mkdir -p "$repo/scripts" && cp "$scan" "$repo/scripts/"
git -C "$repo" add -A && git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -qm init
git -C "$repo" worktree add -q "$T/linked" -b side 2>/dev/null
real=$(cd "$repo" && pwd -P)
default_path() { (unset FORBIDDEN_TERMS_FILE; "$1/scripts/scan-terms.sh" --terms-path); }
t  "the default is .forbidden-terms at the clone's root" 0 "^$real/\.forbidden-terms\$" default_path "$repo"
t  "a linked worktree uses the main clone's file"        0 "^$real/\.forbidden-terms\$" default_path "$T/linked"

done_testing
