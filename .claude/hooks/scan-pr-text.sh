#!/usr/bin/env bash
# Claude Code PreToolUse hook (Bash): block GitHub text that names a consuming repo
# before it's posted. PR, issue, release, and comment text never pass through
# `git push`, so the pre-push hook can't see it.
#
# Design: don't try to parse shell. Slicing a command into "the gh part" with regexes
# kept missing text (quotes, parentheses, continuation lines, escaped quotes), and
# every miss let a term through. Instead:
#   1. Find every gh invocation. If each one is a known read-only command (pr view,
#      run list, an api GET, ...), allow.
#   2. Allow one narrow exemption: the command has exactly one gh invocation, and it
#      names another repo with a literal, unquoted `--repo owner/name`. That's how
#      this session posts to consuming repos, which may name themselves.
#   3. Otherwise scan the WHOLE command (continuation lines joined) and every file it
#      names as a body or field source, with scripts/scan-terms.sh. Block what can't
#      be seen: command substitution, a pipe into gh, stdin bodies, relative body
#      files after a `cd`, unreadable files.
# Any gh subcommand not on the read-only list counts as publishing, so new or
# unusual subcommands are scanned, not waved through.
#
# Exit 0 = allow, 2 = block (stderr is what Claude sees). Settings also set
# "onFailure": "block", so a crash or timeout blocks too.
set -uo pipefail

block() { echo "scan-pr-text: $*" >&2; exit 2; }

input=$(cat) || block "couldn't read the hook input"
case "$input" in *gh*) ;; *) exit 0 ;; esac   # fast path: nothing mentions gh
command -v jq >/dev/null || block "jq is missing, so this gh command can't be checked; install jq"
tool=$(jq -r '.tool_name // ""' <<<"$input" 2>/dev/null) || block "couldn't parse the hook input"
[ "$tool" = "Bash" ] || exit 0
cmd=$(jq -r '.tool_input.command // ""' <<<"$input" 2>/dev/null) || block "couldn't read the command"
cwd=$(jq -r '.cwd // "."' <<<"$input" 2>/dev/null) || cwd=.

# Join backslash-continued lines, so flags on later lines belong to their command.
joined=$(awk '{ if (sub(/\\$/, "")) printf "%s ", $0; else print }' <<<"$cmd")

# A gh word: not part of a longer word; may be quoted, escaped, or a path (/x/gh).
gh_any='(^|[^[:alnum:]_.-])["'"'"'\\]?gh["'"'"']?([^[:alnum:]_.-]|$)'
grep -qE -- "$gh_any" <<<"$joined" || exit 0

kit=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}
scan=$kit/scripts/scan-terms.sh
[ -x "$scan" ] || block "can't find $scan"
# owner/repo from any remote form (https, ssh, ssh host aliases), lowercased.
slug() { sed -E 's#\.git$##; s#/+$##; s#^.*[:/]([^/:]+/[^/:]+)$#\1#' <<<"$1" | tr '[:upper:]' '[:lower:]'; }
kit_slug=$(slug "$(git -C "$kit" remote get-url origin 2>/dev/null)")
case "$kit_slug" in */*) ;; *) block "can't read this repo's origin" ;; esac

# Every gh invocation with its next two words.
calls=$(grep -oE -- '(^|[^[:alnum:]_.-])["'"'"'\\]?gh["'"'"']?[[:space:]]+[[:alnum:]_-]+([[:space:]]+[[:alnum:]_-]+)?' <<<"$joined" \
	| sed -E 's/^[^g]*gh["'"'"']?[[:space:]]+//')
n_words=$(grep -oE -- "$gh_any" <<<"$joined" | wc -l | tr -d ' ')
n_calls=$(grep -c . <<<"$calls")

api_write='(^|[[:space:]])(-f|-F|--field|--raw-field|--input|-X[[:space:]]*(POST|PATCH|PUT|DELETE)|--method[[:space:]=]+(POST|PATCH|PUT|DELETE))([[:space:]=]|$)'
publishing=0
[ "$n_calls" -eq "$n_words" ] || publishing=1    # a gh word we couldn't read as a call
while IFS= read -r call; do
	[ -n "$call" ] || continue
	read -r sub verb _ <<<"$call"
	case "$sub $verb" in
		"pr view"|"pr list"|"pr checks"|"pr diff"|"pr status"|"pr checkout"|\
		"issue view"|"issue list"|"issue status"|\
		"run list"|"run view"|"run watch"|"run download"|\
		"release view"|"release list"|"release download"|\
		"repo view"|"repo clone"|"auth status"|"workflow list"|"workflow view"|\
		"label list"|"ruleset list"|"ruleset view"|"cache list"|"status "*|"search "*)
			;;
		"api "*)
			grep -qE -- "$api_write" <<<"$joined" && publishing=1 ;;
		*) publishing=1 ;;
	esac
done <<<"$calls"
[ $publishing -eq 1 ] || exit 0

# The one exemption: a single gh invocation naming another repo with a literal,
# unquoted --repo. Escaped characters and quoted text are removed first, so a body
# can't smuggle in its own --repo.
if [ "$n_words" -eq 1 ]; then
	bare=$(sed -E 's/\\.//g' <<<"$joined" | sed -E "s/'[^']*'//g; s/\"[^\"]*\"//g")
	repo=$(grep -oE '(^|[[:space:]])(-R|--repo)(=|[[:space:]]+)[^[:space:]]+' <<<"$bare" | head -1 \
		| sed -E 's/^[[:space:]]*(-R|--repo)(=|[[:space:]]+)//')
	if grep -qE '^([^/[:space:]$-][^/[:space:]$]*/[^/[:space:]$]+|https?://[^[:space:]$]+)$' <<<"$repo" \
		&& [ "$(slug "$repo")" != "$kit_slug" ]; then
		exit 0
	fi
fi

# Text the hook can't see.
grep -qE '\$\(|`' <<<"$joined" && block "this command builds text with command substitution, which can't be checked; write it to a file and pass --body-file"
grep -qE -- '\|[[:space:]]*["'"'"'\\]?([^[:space:]|]*/)?gh["'"'"']?[[:space:]]' <<<"$joined" \
	&& block "this command pipes into gh, which can't be checked; write the text to a file and pass --body-file"
grep -qE -- '(--body-file|--notes-file|--input|-F|--field)(=|[[:space:]]*)(-|/dev/stdin)([[:space:]]|$)|=@(-|/dev/stdin)([[:space:]]|$)' <<<"$joined" \
	&& block "the text comes from stdin, which can't be checked; write it to a file and pass --body-file"

# Scan the whole command.
"$scan" - --label "gh command" <<<"$joined" >&2
case $? in 0) ;; 1) block "the command's text names a consuming repo (match above). Remove it before posting." ;; *) block "couldn't scan the command" ;; esac

# Scan every file named as a body or field source, after the first gh word (so an
# earlier `grep -F pattern` isn't mistaken for one).
after_gh=$(grep -oE -- "${gh_any}.*" <<<"$joined" | head -1)
files=$( { grep -oE -- '(^|[[:space:]])(--body-file|--notes-file|--input)(=|[[:space:]]+)("[^"]*"|'"'"'[^'"'"']*'"'"'|[^[:space:]]+)' <<<"$after_gh" \
		| sed -E 's/^[[:space:]]*(--body-file|--notes-file|--input)(=|[[:space:]]+)//'
	grep -oE -- '(^|[[:space:]])-F[[:space:]]*("[^"]*"|'"'"'[^'"'"']*'"'"'|[^[:space:]]+)' <<<"$after_gh" \
		| sed -E 's/^[[:space:]]*-F[[:space:]]*//'
	grep -oE -- '=@("[^"]*"|'"'"'[^'"'"']*'"'"'|[^[:space:]]+)' <<<"$after_gh" | sed -E 's/^=@//'
	} | sed -E 's/^["'"'"']//; s/["'"'"']$//')
has_cd=0
grep -qE '(^|[^[:alnum:]_.-])(cd|pushd)[[:space:]]' <<<"$joined" && has_cd=1
while IFS= read -r f; do
	[ -n "$f" ] || continue
	case "$f" in
		*=@*) f=${f#*=@} ;;
		*=*) continue ;;   # -F key=value: inline text, already scanned with the command
	esac
	f=${f/#\~/$HOME}
	case "$f" in
		/*) ;;
		*) [ $has_cd -eq 0 ] || block "relative file '$f' after a cd: can't tell which file gh will read; use an absolute path"
		   f=$cwd/$f ;;
	esac
	[ -r "$f" ] || block "can't read $f (the text this gh call posts)"
	"$scan" "$f" >&2
	case $? in 0) ;; 1) block "$f names a consuming repo (match above). Remove it before posting." ;; *) block "couldn't scan $f" ;; esac
done <<<"$files"
exit 0
