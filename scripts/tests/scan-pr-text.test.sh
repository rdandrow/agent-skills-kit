#!/usr/bin/env bash
# shellcheck disable=SC2016  # patterns and commands here hold literal $ and backticks
# Cases for .claude/hooks/scan-pr-text.sh: a Bash command goes in as PreToolUse hook
# input, and the hook allows it (exit 0) or blocks it (exit 2, with a reason).
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
hook=$KIT/.claude/hooks/scan-pr-text.sh

# A stand-in for the kit repo: the hook asks it for its remotes and its scan script.
kit=$T/kit
git init -q "$kit" && git -C "$kit" remote add origin https://github.com/example-owner/example-kit.git
mkdir -p "$kit/scripts" && cp "$KIT/scripts/scan-terms.sh" "$kit/scripts/"
printf 'acme-shop  # a made-up consuming repo\n' >"$T/terms"
export FORBIDDEN_TERMS_FILE=$T/terms CLAUDE_PROJECT_DIR=$kit HOME=$T/userhome
mkdir -p "$T/userhome" "$T/cwd/sub"

printf 'A clean body.\n' >"$T/clean.md"
printf 'This fixes acme-shop.\n' >"$T/leak.md"
printf 'A clean relative body.\n' >"$T/cwd/rel.md"
printf 'relative leak: acme-shop\n' >"$T/cwd/rel-leak.md"
printf 'home leak: acme-shop\n' >"$T/userhome/note.md"

# run <command>: what the hook does with this Bash command, run from $T/cwd.
run() { jq -n --arg c "$1" --arg d "$T/cwd" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | "$hook"; }
allow() { t "allow: $1" 0 '' run "$2"; }
block() { t "block: $1" 2 "$2" run "$3"; }
api=repos/example-owner/example-kit

# --- not a publishing gh call: allowed without scanning -------------------------------
allow "a command with no gh in it"                 "ls -la"
allow "gh only inside another word"                "echo light and high acme-shop"
allow "gh as quoted text, not a command"           "echo 'gh pr create --title acme-shop'"
allow "a read-only gh command"                     "gh pr view 12"
allow "several read-only gh commands"              "gh pr list; gh run list --limit 3 && gh pr checks 4"
allow "a read-only command naming a term"          "gh pr view 12 --json title -q acme-shop"
allow "gh by path, read-only"                      "/opt/homebrew/bin/gh run view 5"
allow "an api GET"                                 "gh api $api/pulls"
allow "an api call with an explicit GET"           "gh api -X GET $api/pulls"
other_tool() { jq -n '{tool_name: "Write", tool_input: {content: "gh pr create --title acme-shop"}}' | "$hook"; }
t "allow: a tool other than Bash" 0 '' other_tool

# --- publishing, and clean: allowed after a scan ---------------------------------------
allow "a clean title and body file"                "gh pr create --title 'Fix the parser' --body-file $T/clean.md"
allow "--body-file=<file>"                         "gh pr edit 7 --body-file=$T/clean.md"
allow "a clean inline body"                        "gh pr comment 5 --body 'Looks fine'"
allow "a relative body file, no cd"                "gh pr edit 7 --body-file rel.md"
allow "a clean file uploaded as an argument"       "gh release create v1 $T/clean.md --notes 'First'"
allow "a separator inside quotes isn't a new call" "gh pr create --title 'one; two | three' --body-file $T/clean.md"
allow "a field with plain text"                    "gh api -X POST $api/issues -f title=Clean"

# --- the one exemption: a single gh call that names another repo ------------------------
allow "--repo names another repo"                  "gh pr create --repo other-owner/acme-shop --title 'acme-shop: fix'"
allow "-R names another repo"                      "gh issue create -R other-owner/acme-shop --title 'acme-shop'"
allow "--repo=<other>"                             "gh pr create --repo=other-owner/acme-shop --title 'acme-shop'"
allow "-R<other> with no space"                    "gh pr create -Rother-owner/acme-shop --title 'acme-shop'"
allow "--repo as a URL to another repo"            "gh pr create --repo https://github.com/other-owner/acme-shop --title 'acme-shop'"
block "--repo naming this repo is not exempt"      "command's text names" "gh pr create --repo example-owner/example-kit --title 'acme-shop'"
block "this repo, in different case"               "command's text names" "gh pr create --repo Example-Owner/Example-Kit --title 'acme-shop'"
block "--repo from a variable is not exempt"       "command's text names" "gh pr create --repo \$TARGET --title 'acme-shop'"
block "two gh calls are never exempt"              "command's text names" "gh pr view 1; gh pr create --repo other-owner/x --title 'acme-shop'"

# --- publishing, with a term: blocked ---------------------------------------------------
block "a term in the title"                        "command's text names" "gh pr create --title 'Fix acme-shop bug' --body-file $T/clean.md"
block "a term in the title, other case"            "command's text names" "gh pr create --title 'Fix ACME-SHOP bug' --body-file $T/clean.md"
block "a term in the body file"                    "leak\.md names a consuming repo" "gh pr create --title Clean --body-file $T/leak.md"
block "a term in --body-file=<file>"               "leak\.md names"       "gh pr edit 7 --body-file=$T/leak.md"
block "a term in a relative body file"             "rel-leak\.md names"   "gh pr edit 7 --body-file rel-leak.md"
block "a term in a body file under ~"              "note\.md names"       "gh pr edit 7 --body-file ~/note.md"
block "a term in an inline body"                   "command's text names" "gh pr comment 5 --body 'see acme-shop'"
block "a term in an issue title"                   "command's text names" "gh issue create --title 'acme-shop is down'"
block "a term in release notes"                    "command's text names" "gh release create v1 --notes 'for acme-shop'"
block "a term in a notes file"                     "leak\.md names"       "gh release create v1 --notes-file $T/leak.md"
block "a term in a merge subject"                  "command's text names" "gh pr merge 5 --subject 'acme-shop'"
block "a term in an uploaded file"                 "leak\.md names"       "gh gist create $T/leak.md"
block "a term in an api field"                     "command's text names" "gh api -X POST $api/issues -f title=acme-shop"
block "a term in an api field file"                "leak\.md names"       "gh api $api/issues -F body=@$T/leak.md"
block "a term in an api --input file"              "leak\.md names"       "gh api $api/issues --input $T/leak.md"
block "an unknown gh command counts as publishing" "command's text names" "gh frobnicate acme-shop"
block "a term on a later line"                     "command's text names" "cat $T/clean.md
gh pr create --title acme-shop"

# --- text the hook can't see: blocked ----------------------------------------------------
# Built from pieces, so this file's own text holds no command substitution.
open='$(' close=')' tick='`'
block "command substitution"                       "command substitution" "gh pr create --title \"${open}cat $T/clean.md${close}\""
block "backticks"                                  "command substitution" "gh pr create --title ${tick}cat $T/clean.md${tick}"
block "a pipe into gh"                             "pipes into gh"        "cat $T/clean.md | gh pr create --title Clean --body-file $T/clean.md"
block "a body from stdin"                          "stdin"                "gh pr create --title Clean --body-file -"
block "a body from /dev"                           "can't be checked"     "gh pr create --title Clean --body-file /dev/stdin"
block "a relative body file after cd"              "after a cd"           "cd sub && gh pr create --title Clean --body-file rel.md"
block "a body file the same command writes"        "used earlier"         "cp $T/leak.md $T/clean.md; gh pr create --title Clean --body-file $T/clean.md"
block "a body file that doesn't exist"             "can't read"           "gh pr create --title Clean --body-file $T/no-such.md"

# --- when the hook itself can't work: blocked (it fails closed) ---------------------------
garbage() { printf 'not json, but it says gh pr create\n' | "$hook"; }
t "block: input that isn't JSON" 2 "couldn't" garbage
no_terms() { FORBIDDEN_TERMS_FILE=$T/nope run "gh pr create --title Clean"; }
t "block: no terms file" 2 "couldn't scan" no_terms
no_remotes() {
	git init -q "$T/bare-kit"; mkdir -p "$T/bare-kit/scripts"; cp "$KIT/scripts/scan-terms.sh" "$T/bare-kit/scripts/"
	CLAUDE_PROJECT_DIR=$T/bare-kit run "gh pr create --title Clean"
}
t "block: this repo has no remotes" 2 "can't read this repo's remotes" no_remotes
mkdir -p "$T/empty-kit"
no_scan() { CLAUDE_PROJECT_DIR=$T/empty-kit run "$1"; }
t "block: the scan script is missing" 2 "can't find" no_scan "gh pr create --title Clean"
t "allow: a read-only command needs none of that" 0 '' no_scan "gh pr view 3"

done_testing
