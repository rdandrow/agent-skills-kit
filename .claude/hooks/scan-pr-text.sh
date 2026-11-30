#!/usr/bin/env bash
# Claude Code PreToolUse hook (Bash): block GitHub text that names a consuming repo
# before it's posted to this public repo. PR, issue, and release titles, bodies, and
# comments never pass through `git push`, so the pre-push hook can't see them.
#
# Reads the hook input (JSON) on stdin. Acts only on Bash commands that publish text
# with gh: `gh pr create|edit|comment|review`, `gh issue create|edit|comment`,
# `gh release create|edit`. Enforces only when that command targets THIS repo (its
# --repo/-R, or else the directory the command runs in, has this repo's origin), so
# PRs this session opens in consuming repos can still name those repos.
#
# What it scans with scripts/scan-terms.sh: the whole command (inline --title/--body
# text and heredocs included) and every --body-file/-F/--notes-file it names.
#
# Exit 0 = allow; exit 2 = block (stderr is shown to Claude as the reason). Hooks fail
# open by default, so every internal problem here exits 2 when the command looks like
# a publishing command (settings also set "onFailure": "block").
set -uo pipefail

block() { echo "scan-pr-text: $*" >&2; exit 2; }

input=$(cat) || exit 0
# Fast path: most Bash calls have nothing to do with gh.
case "$input" in *gh*) ;; *) exit 0 ;; esac

command -v jq >/dev/null || block "jq is missing, so this command can't be checked; install jq"
tool=$(jq -r '.tool_name // empty' <<<"$input") || block "couldn't parse the hook input"
[ "$tool" = "Bash" ] || exit 0
cmd=$(jq -r '.tool_input.command // empty' <<<"$input") || block "couldn't read the command"
cwd=$(jq -r '.cwd // empty' <<<"$input")

publish_re='(^|[;&|(`[:space:]])gh[[:space:]]+(pr[[:space:]]+(create|edit|comment|review)|issue[[:space:]]+(create|edit|comment)|release[[:space:]]+(create|edit))([[:space:]]|$)'
grep -Eq -- "$publish_re" <<<"$cmd" || exit 0

kit=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}
scan=$kit/scripts/scan-terms.sh
[ -x "$scan" ] || block "can't find $scan"

# owner/repo from a GitHub URL or an owner/repo string, lowercased.
slug() { sed -E 's#^.*github\.com[:/]##; s#\.git$##; s#/+$##' <<<"$1" | tr '[:upper:]' '[:lower:]'; }
kit_slug=$(slug "$(git -C "$kit" remote get-url origin 2>/dev/null)")
[ -n "$kit_slug" ] || block "can't read this repo's origin"

# The directory the gh command runs in: the last `cd <dir>` before it, else the hook's cwd.
dir=$cwd
last_cd=$(grep -oE '(^|[;&|[:space:]])cd[[:space:]]+[^;&|[:space:]]+' <<<"${cmd%%gh *}" | tail -1 | sed -E 's/^.*cd[[:space:]]+//')
if [ -n "$last_cd" ]; then
	last_cd=${last_cd/#\~/$HOME}
	case "$last_cd" in /*) dir=$last_cd ;; *) dir=$cwd/$last_cd ;; esac
fi

repo_arg=$(grep -oE '(^|[[:space:]])(-R|--repo)(=|[[:space:]]+)[^[:space:]]+' <<<"$cmd" | head -1 | sed -E 's/^[[:space:]]*(-R|--repo)(=|[[:space:]]+)//; s/^["'"'"']//; s/["'"'"']$//')
if [ -n "$repo_arg" ]; then
	target=$(slug "$repo_arg")
else
	target=$(slug "$(git -C "$dir" remote get-url origin 2>/dev/null)")
	[ -n "$target" ] || block "can't tell which repo this gh command targets (no --repo, and $dir has no origin); add --repo"
fi
[ "$target" = "$kit_slug" ] || exit 0

# Scan the command text itself.
"$scan" - --label "gh command" <<<"$cmd"
case $? in 0) ;; 1) block "the command's text names a consuming repo (see above). Remove it before posting." ;; *) block "couldn't scan the command" ;; esac

# Scan every body/notes file it names.
files=$(grep -oE '(^|[[:space:]])(--body-file|--notes-file|-F)(=|[[:space:]]+)("[^"]*"|'"'"'[^'"'"']*'"'"'|[^[:space:]]+)' <<<"$cmd" \
	| sed -E 's/^[[:space:]]*(--body-file|--notes-file|-F)(=|[[:space:]]+)//; s/^["'"'"']//; s/["'"'"']$//')
while IFS= read -r f; do
	[ -n "$f" ] || continue
	[ "$f" = "-" ] && block "the body comes from stdin, which this hook can't check; write it to a file and pass --body-file"
	f=${f/#\~/$HOME}
	case "$f" in /*) ;; *) f=$dir/$f ;; esac
	[ -r "$f" ] || block "can't read body file $f"
	"$scan" "$f"
	case $? in 0) ;; 1) block "$f names a consuming repo (see above). Remove it before posting." ;; *) block "couldn't scan $f" ;; esac
done <<<"$files"
exit 0
