#!/usr/bin/env bash
# Claude Code PreToolUse hook (Bash): block GitHub text that names a consuming repo
# before it's posted. PR, issue, release, gist, and comment text never pass through
# `git push`, so the pre-push hook can't see it.
#
# Scope: a safety net for ACCIDENTAL leaks (a repo name in a title, body, or body
# file). It reads shell text, so a deliberately obfuscated command can get past it.
# The primary controls stay the pre-push hook and scanning PR text with
# scripts/scan-terms.sh before posting (CLAUDE.md "Before opening a PR").
#
# How it decides, using a small shell tokenizer (quotes, escapes, and ; & | ( )
# newline separators are respected):
#   1. Find every gh call (a `gh` token, or a path ending in /gh, up to the next
#      separator). If every call is a known read-only command, allow.
#   2. One exemption: exactly one gh call, whose own arguments name another repo with
#      a literal --repo/-R owner/name (not a variable; "another" means none of this
#      repo's remotes).
#   3. Otherwise: block what can't be seen (command substitution, a pipe into gh,
#      stdin or /dev, /proc paths, a relative file after `cd`, a body file the same
#      command touches before gh, unreadable files); then scan the whole command and
#      every file a gh call reads: body/notes/input flags, -F/--field key=@file, and
#      any argument that is an existing file (gist and release uploads).
#   4. Last, for `gh pr create` and for a `gh pr edit` that replaces the body: the
#      body must hold the four parts of this repo's test plan ("Checked against the
#      tool", "Trial run", a /code-review level on or just after a line that names
#      code-review, "other-skills search"). `--help` is let through.
# Unknown gh subcommands count as publishing. Exit 0 = allow, 2 = block (stderr is
# what Claude sees). Settings also set "onFailure": "block" for crashes and timeouts.
set -uo pipefail

block() { echo "scan-pr-text: $*" >&2; exit 2; }

input=$(cat) || block "couldn't read the hook input"
case "$input" in *gh*) ;; *) exit 0 ;; esac   # fast path
command -v jq >/dev/null || block "jq is missing, so this command can't be checked; install jq"
tool=$(jq -r '.tool_name // ""' <<<"$input" 2>/dev/null) || block "couldn't parse the hook input"
[ "$tool" = "Bash" ] || exit 0
cmd=$(jq -r '.tool_input.command // ""' <<<"$input" 2>/dev/null) || block "couldn't read the command"
cwd=$(jq -r '.cwd // "."' <<<"$input" 2>/dev/null) || cwd=.

# Tokenize like the shell: one token per line; separators as "\001SEP<char>".
# Newlines inside a quoted token become spaces.
tokens=$(printf '%s' "$cmd" | awk 'BEGIN { RS = "\001" }
function emit() { if (has || tok != "") { gsub(/\n/, " ", tok); print tok }; tok = ""; has = 0 }
{
	s = $0; n = length(s); tok = ""; has = 0; q = ""
	for (i = 1; i <= n; i++) {
		c = substr(s, i, 1)
		if (q == "1") { if (c == "\047") q = ""; else tok = tok c; continue }
		if (q == "2") {
			if (c == "\\" && i < n) { i++; tok = tok substr(s, i, 1); continue }
			if (c == "\"") q = ""; else tok = tok c; continue
		}
		if (c == "\\" && i < n) { i++; d = substr(s, i, 1); if (d != "\n") tok = tok d; has = 1; continue }
		if (c == "\047") { q = "1"; has = 1; continue }
		if (c == "\"") { q = "2"; has = 1; continue }
		if (c == " " || c == "\t") { emit(); continue }
		if (c == ";" || c == "&" || c == "|" || c == "(" || c == ")" || c == "\n") { emit(); print "\001SEP" c; continue }
		tok = tok c
	}
	emit()
}')
toks=()
while IFS= read -r t; do toks+=("$t"); done <<<"$tokens"
sep=$'\001SEP'
is_gh() { case "$1" in gh | */gh) return 0 ;; *) return 1 ;; esac; }

# Locate gh calls: start index of each `gh` token, and the token before it.
starts=()
for i in "${!toks[@]}"; do is_gh "${toks[$i]}" && starts+=("$i"); done
[ ${#starts[@]} -gt 0 ] || exit 0

# Token range of call k: (start+1 .. next separator - 1).
call_end() {
	local j=$(($1 + 1))
	while [ "$j" -lt ${#toks[@]} ] && [ "${toks[$j]:0:4}" != "$sep" ]; do j=$((j + 1)); done
	echo "$j"
}

api_is_write() { # tokens of an api call as args
	local t m=""
	for t in "$@"; do
		case "$t" in
			-f* | -F* | --field | --field=* | --raw-field | --raw-field=* | --input | --input=*) return 0 ;;
			-X | --method) m=next ;;
			-X* | --method=*) m=${t#-X}; m=${m#--method=} ;;
			*) [ "$m" = next ] && m=$t ;;
		esac
		case "$m" in [Pp][Oo][Ss][Tt] | [Pp][Aa][Tt][Cc][Hh] | [Pp][Uu][Tt] | [Dd][Ee][Ll][Ee][Tt][Ee]) return 0 ;; esac
	done
	return 1
}

publishing=0
for s in "${starts[@]}"; do
	e=$(call_end "$s")
	args=("${toks[@]:$((s + 1)):$((e - s - 1))}")
	sub=${args[0]:-} verb=${args[1]:-}
	case "$sub $verb" in
		"pr view" | "pr list" | "pr checks" | "pr diff" | "pr status" | "pr checkout" | \
		"issue view" | "issue list" | "issue status" | \
		"run list" | "run view" | "run watch" | "run download" | \
		"release view" | "release list" | "release download" | \
		"repo view" | "repo clone" | "auth status" | "workflow list" | "workflow view" | \
		"label list" | "ruleset list" | "ruleset view" | "cache list" | "status "* | "search "*) ;;
		"api "*) api_is_write "${args[@]}" && publishing=1 ;;
		*) publishing=1 ;;
	esac
done
[ $publishing -eq 1 ] || exit 0

kit=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}
scan=$kit/scripts/scan-terms.sh
[ -x "$scan" ] || block "can't find $scan"
slug() { sed -E 's#\.git$##; s#/+$##; s#^.*[:/]([^/:]+/[^/:]+)$#\1#' <<<"$1" | tr '[:upper:]' '[:lower:]'; }
kit_slugs=" "
for r in $(git -C "$kit" remote 2>/dev/null); do
	kit_slugs="$kit_slugs$(slug "$(git -C "$kit" remote get-url "$r" 2>/dev/null)") "
done
[ "$kit_slugs" != " " ] || block "can't read this repo's remotes"

# The one exemption, from the single gh call's own arguments.
if [ ${#starts[@]} -eq 1 ]; then
	s=${starts[0]}; e=$(call_end "$s"); repo=""
	for ((i = s + 1; i < e; i++)); do
		case "${toks[$i]}" in
			-R | --repo) repo=${toks[$((i + 1))]:-} ;;
			--repo=*) repo=${toks[$i]#--repo=} ;;
			-R?*) repo=${toks[$i]#-R} ;;
		esac
	done
	if grep -qE '^([^/[:space:]$-][^/[:space:]$]*/[^/[:space:]$]+|https?://[^[:space:]$]+)$' <<<"$repo"; then
		case "$kit_slugs" in *" $(slug "$repo") "*) ;; *) exit 0 ;; esac
	fi
fi

# Text the hook can't see.
grep -qE '\$\(|`' <<<"$cmd" && block "this command builds text with command substitution, which can't be checked; write it to a file and pass --body-file"
for s in "${starts[@]}"; do
	[ "$s" -gt 0 ] && [ "${toks[$((s - 1))]}" = "${sep}|" ] \
		&& block "this command pipes into gh, which can't be checked; write the text to a file and pass --body-file"
done
has_cd=0
for t in "${toks[@]}"; do case "$t" in cd | pushd) has_cd=1 ;; esac; done

# Scan the whole command text.
"$scan" - --label "gh command" <<<"$cmd" >&2
case $? in 0) ;; 1) block "the command's text names a consuming repo (match above). Remove it before posting." ;; *) block "couldn't scan the command" ;; esac

# Files each gh call reads, then scan them.
scan_file() { # <path as written> <first token index of the gh call>
	local f=$1 at=$2 k
	case "$f" in -) block "the text comes from stdin, which can't be checked; write it to a file and pass --body-file" ;; esac
	f=${f/#\~/$HOME}
	case "$f" in /dev/* | /proc/*) block "'$f' can't be checked; write the text to a regular file and pass --body-file" ;; esac
	case "$f" in
		/*) ;;
		*) [ $has_cd -eq 0 ] || block "relative file '$1' after a cd: can't tell which file gh reads; use an absolute path"
		   f=$cwd/$f ;;
	esac
	for ((k = 0; k < at; k++)); do
		[ "${toks[$k]}" = "$1" ] && block "'$1' is used earlier in the same command; post it in a separate command so the hook scans what gh reads"
	done
	[ -r "$f" ] || block "can't read $f (the text this gh call posts)"
	"$scan" "$f" >&2
	case $? in 0) ;; 1) block "$f names a consuming repo (match above). Remove it before posting." ;; *) block "couldn't scan $f" ;; esac
}
for s in "${starts[@]}"; do
	e=$(call_end "$s")
	for ((i = s + 1; i < e; i++)); do
		t=${toks[$i]} nxt=${toks[$((i + 1))]:-}
		case "$t" in
			--body-file | --notes-file | --input) scan_file "$nxt" "$s" ;;
			--body-file=* | --notes-file=* | --input=*) scan_file "${t#*=}" "$s" ;;
			-F | --field) case "$nxt" in *=@*) scan_file "${nxt#*=@}" "$s" ;; *=*) ;; *) scan_file "$nxt" "$s" ;; esac ;;
			--field=*=@*) scan_file "${t#*=@}" "$s" ;;
			-F?*) v=${t#-F}; case "$v" in *=@*) scan_file "${v#*=@}" "$s" ;; *=*) ;; *) scan_file "$v" "$s" ;; esac ;;
			-f?*=@* | --raw-field=*) ;;
			-*) ;;
			*)  # positional: an existing file is uploaded (gist, release assets)
				p=${t/#\~/$HOME}; case "$p" in /*) ;; *) p=$cwd/$p ;; esac
				[ -f "$p" ] && scan_file "$t" "$s" ;;
		esac
	done
done

# A pull request for this repo carries its test plan (CLAUDE.md, "Before opening a PR",
# step 6). The reviewer and the next session rely on it, and nothing else checks that
# it's there: refuse a `gh pr create`, or a `gh pr edit` that replaces the body, whose
# body lacks one of the four parts every PR here records. (Other repos' PRs left above,
# through the --repo exemption.)
for s in "${starts[@]}"; do
	e=$(call_end "$s")
	# The verb is the first word after `pr` that isn't a flag (`gh pr -R o/r create`).
	[ "${toks[$((s + 1))]:-}" = pr ] || continue
	verb="" asks_help=0
	for ((i = s + 2; i < e; i++)); do
		t=${toks[$i]}
		case "$t" in
			--help | -h) asks_help=1 ;;
			-R | --repo) [ -n "$verb" ] || i=$((i + 1)) ;;
			-*) ;;
			*) [ -n "$verb" ] || verb="pr $t" ;;
		esac
	done
	case "$verb" in "pr create" | "pr edit") ;; *) continue ;; esac
	[ $asks_help -eq 0 ] || continue   # prints the help, opens nothing
	body="" has_body=0
	for ((i = s + 2; i < e; i++)); do
		t=${toks[$i]} nxt=${toks[$((i + 1))]:-} f=""
		case "$t" in
			-b?*) body="$body"$'\n'"${t#-b}"; has_body=1 ;;
			--body-file | -F) f=$nxt ;;
			--body-file=*) f=${t#*=} ;;
			-F?*) f=${t#-F} ;;
			--body | -b) body="$body"$'\n'"$nxt"; has_body=1 ;;
			--body=*) body="$body"$'\n'"${t#*=}"; has_body=1 ;;
		esac
		[ -n "$f" ] || continue
		f=${f/#\~/$HOME}; case "$f" in /*) ;; *) f=$cwd/$f ;; esac
		body="$body"$'\n'"$(cat "$f" 2>/dev/null)" || block "can't read $f (the PR body)"
		has_body=1
	done
	if [ $has_body -eq 0 ]; then
		[ "$verb" = "pr edit" ] && continue   # a title, label, or base change: the body stays
		block "a pull request for this repo needs its test plan: write the body to a file and pass --body-file (CLAUDE.md, \"Before opening a PR\", step 6)"
	fi
	missing=""
	grep -qi 'checked against the tool' <<<"$body" || missing="$missing, a \"Checked against the tool\" list (or \"none\")"
	grep -qi 'trial run' <<<"$body" || missing="$missing, a \"Trial run\" line (or \"n/a (wording only)\")"
	# The level: a whole word, on a line that names code-review or on the line after it.
	awk '{ l = " " tolower($0) " " }
		(l ~ /code-review/ || prev ~ /code-review/) && l ~ /[^a-z](low|medium|high|xhigh|max|ultra)[^a-z]/ { ok = 1 }
		{ prev = l }
		END { exit !ok }' <<<"$body" || missing="$missing, the /code-review level (\"/code-review high: …\") and its findings"
	grep -qiE 'other[- ]skills search|search(ed)? (of )?the other skills' <<<"$body" || missing="$missing, the other-skills search"
	[ -z "$missing" ] || block "the PR body lacks:${missing#,}. Each is part of this repo's test plan (CLAUDE.md, \"Before opening a PR\", step 6): add it, or say there why it doesn't apply."
done
exit 0
