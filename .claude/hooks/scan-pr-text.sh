#!/usr/bin/env bash
# Claude Code PreToolUse hook (Bash): block GitHub text that names a consuming repo
# before it's posted. PR, issue, release, and comment text never pass through
# `git push`, so the pre-push hook can't see it.
#
# Reads the hook input (JSON) on stdin. Acts on Bash commands that run gh to post
# text: `gh pr create|new|edit|comment|review|merge`, `gh issue create|new|edit|comment`,
# `gh release create|new|edit`, and `gh api` calls that send data. For each such gh
# call it scans the call's text (inline titles, bodies, subjects) and every
# --body-file/-F/--notes-file it names, with scripts/scan-terms.sh.
#
# The only exemption: the gh call itself names a different repo with a literal
# `--repo owner/name` (or -R). That's how PRs this session opens in consuming repos
# can still name those repos. Anything else is scanned: guessing the target from
# `cd`, origin, or GH_REPO would fail open whenever the guess is wrong.
#
# Fails closed: exit 2 (block; stderr is shown to Claude) when it can't parse the
# input, read a body file, or see the body (command substitution, stdin, a pipe into
# gh). Settings also set "onFailure": "block" for crashes and timeouts.
set -uo pipefail

block() { echo "scan-pr-text: $*" >&2; exit 2; }

input=$(cat) || block "couldn't read the hook input"
command -v jq >/dev/null || { case "$input" in *gh*) block "jq is missing, so this gh command can't be checked; install jq" ;; *) exit 0 ;; esac; }
parsed=$(jq -r '[(.tool_name // ""), (.tool_input.command // "")] | @json' <<<"$input" 2>/dev/null) \
	|| { case "$input" in *gh*) block "couldn't parse the hook input" ;; *) exit 0 ;; esac; }
tool=$(jq -r '.[0]' <<<"$parsed")
cmd=$(jq -r '.[1]' <<<"$parsed")
[ "$tool" = "Bash" ] || exit 0
# Fast path: the command never mentions gh as a word.
grep -qE '(^|[^[:alnum:]_-])gh([^[:alnum:]_-]|$)' <<<"$cmd" || exit 0

kit=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}
scan=$kit/scripts/scan-terms.sh
[ -x "$scan" ] || block "can't find $scan"
slug() { sed -E 's#^.*github\.com[:/]##; s#\.git$##; s#/+$##' <<<"$1" | tr '[:upper:]' '[:lower:]'; }
kit_slug=$(slug "$(git -C "$kit" remote get-url origin 2>/dev/null)")
[ -n "$kit_slug" ] || block "can't read this repo's origin"

# Split the command into segments at && || ; & ( ) backticks and newlines. A single
# pipe starts its segment with "|", so a pipe into gh can be spotted.
segments=$(awk '{ gsub(/\|\|/, "\n"); gsub(/&&/, "\n"); gsub(/[;&()`]/, "\n"); gsub(/\|/, "\n|"); print }' <<<"$cmd")

gh_word='(^|[[:space:]]|/)gh[[:space:]]+'
publish_re="${gh_word}(pr[[:space:]]+(create|new|edit|comment|review|merge)|issue[[:space:]]+(create|new|edit|comment)|release[[:space:]]+(create|new|edit))([[:space:]]|$)"
api_re="${gh_word}api([[:space:]]|$)"
api_write_re='(^|[[:space:]])(-f|-F|--field|--raw-field|--input|-X[[:space:]]*(POST|PATCH|PUT)|--method[[:space:]=]+(POST|PATCH|PUT))([[:space:]=]|$)'

while IFS= read -r seg; do
	sep=${seg:0:1}
	if grep -qE -- "$publish_re" <<<"$seg"; then
		:
	elif grep -qE -- "$api_re" <<<"$seg" && grep -qE -- "$api_write_re" <<<"$seg"; then
		:
	else
		continue
	fi

	# Exempt only a literal --repo/-R naming a different repo, in this gh call.
	# Quoted text is removed first, so a body that mentions "--repo x/y" can't exempt
	# itself; a quoted --repo value just gets no exemption (scanned, the safe side).
	unquoted=$(sed -E "s/'[^']*'//g; s/\"[^\"]*\"//g" <<<"$seg")
	repo=$(grep -oE '(^|[[:space:]])(-R|--repo)(=|[[:space:]]+)[^[:space:]]+' <<<"$unquoted" | head -1 \
		| sed -E 's/^[[:space:]]*(-R|--repo)(=|[[:space:]]+)//; s/^["'"'"']//; s/["'"'"']$//')
	# Only a literal owner/name (or a GitHub URL) counts: not a variable, not the next
	# flag (which is what's left when a quoted value was removed above).
	if grep -qE '^([^/[:space:]$-][^/[:space:]$]*/[^/[:space:]$]+|https?://[^[:space:]$]+)$' <<<"$repo" \
		&& [ "$(slug "$repo")" != "$kit_slug" ]; then
		continue
	fi

	# Bodies the hook can't see.
	[ "$sep" = "|" ] && block "this gh call reads stdin from a pipe, which can't be checked; write the text to a file and pass --body-file"
	grep -qE '\$\(|`' <<<"$cmd" && block "this command builds gh text with command substitution, which can't be checked; write it to a file and pass --body-file"
	grep -qE '(--body-file|--notes-file|--input|(^|[[:space:]])-F)(=|[[:space:]]*)(-|/dev/stdin)([[:space:]]|$)' <<<"$seg" \
		&& block "the text comes from stdin, which can't be checked; write it to a file and pass --body-file"

	"$scan" - --label "gh command" <<<"$seg" >&2
	case $? in 0) ;; 1) block "the gh command's text names a consuming repo (match above). Remove it before posting." ;; *) block "couldn't scan the command" ;; esac

	# Every file this gh call reads text from (also the attached short form: -Fbody.md).
	files=$(grep -oE '(^|[[:space:]])(--body-file|--notes-file|--input|-F)(=|[[:space:]]*)("[^"]*"|'"'"'[^'"'"']*'"'"'|[^[:space:]]+)' <<<"$seg" \
		| sed -E 's/^[[:space:]]*(--body-file|--notes-file|--input|-F)(=|[[:space:]]*)//; s/^["'"'"']//; s/["'"'"']$//')
	while IFS= read -r f; do
		[ -n "$f" ] || continue
		# API fields: -F key=value is inline text (already scanned with the command);
		# -F key=@file reads a file, so scan that file.
		case "$f" in
			*=@*) f=${f#*=@} ;;
			*=*) [ -f "$f" ] || continue ;;
			@*) f=${f#@} ;;
		esac
		f=${f/#\~/$HOME}
		case "$f" in /*) ;; *) f=$(jq -r '.cwd // "."' <<<"$input")/$f ;; esac
		[ -r "$f" ] || block "can't read $f (the text this gh call posts)"
		"$scan" "$f" >&2
		case $? in 0) ;; 1) block "$f names a consuming repo (match above). Remove it before posting." ;; *) block "couldn't scan $f" ;; esac
	done <<<"$files"
done <<<"$segments"

exit 0
