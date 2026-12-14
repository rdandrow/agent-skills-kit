#!/usr/bin/env bash
# The mechanical half of a kit PR audit (.claude/skills/kit-pr-audit): the checks that
# need no judgment, run the same way every time, and what a fix would cost in eval
# runs. It changes nothing: no checkout, no push, no post. The audit still reads the
# diff and verifies every finding; a line here is a lead.
#
# Usage:
#   scripts/audit-claims.sh <pr number> [--touch <path>...]
#
# It prints, for the PR in the repo this script is in:
#   - the head commit, checked against a fresh fetch of pull/<n>/head, and whether the
#     PR comes from a fork
#   - CI: each check on the head, and whether the required one (Kit checks) passed
#   - the names scan (scan-terms.sh) on the diff, on every commit (message, author and
#     committer, added lines), on the body, and on the title and branch name
#   - each eval suite: unchanged since the branch left its base, stamped for the head,
#     or no stamp. Stamps live in the clone that ran the evals: "no stamp" on a PR
#     built on another machine means "cannot be checked here"
#   - the commits, each marked by whether the body names its short hash: one the body
#     never names is one no review round or run in the test plan claims
#   - with --touch: the suites that lose their stamp if a fix edits those files, and
#     about what each costs to run again (a quarter a case, three runs each)
#
# The body is read to scan it and to look for hashes, never printed. The commit marks
# still pass on what the author claimed, so run this at the audit's claims step
# (kit-pr-audit section 3), after the diff has been read, not when the PR is fetched.
# The stamp comparison is the pre-push hook's: with where the branch left its base.
#
# Environment (for the tests, mostly):
#   KIT_AUDIT_GH      the gh to run (default: gh on PATH)
#   KIT_AUDIT_REMOTE  the remote the PR targets (default: origin)
#   KIT_AUDIT_REPO    its <owner/name> (default: read from the remote URL)
#   KIT_EVAL_STAMPS, FORBIDDEN_TERMS_FILE   as in lib/eval-stamp.sh and scan-terms.sh
#
# Exit: 0 every check held, 1 something needs a look (each marked ✘), 2 the checks
# could not run (bad arguments, no gh or jq, a failed fetch, a scan that could not run).
set -uo pipefail

REQUIRED_CHECK="Kit checks"
CASE_CENTS=25

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
die() { echo "audit-claims: $*" >&2; exit 2; }

pr="" touch_paths=()
while [ $# -gt 0 ]; do
	case "$1" in
		--touch)
			shift
			[ $# -gt 0 ] || die "--touch needs at least one path"
			while [ $# -gt 0 ]; do touch_paths+=("$1"); shift; done ;;
		-*) die "unknown option: $1" ;;
		*) [ -z "$pr" ] || die "one PR number, then --touch <path>..."; pr=$1; shift ;;
	esac
done
case "$pr" in ""|*[!0-9]*) die "usage: audit-claims.sh <pr number> [--touch <path>...]" ;; esac

gh_bin=${KIT_AUDIT_GH:-gh}
remote=${KIT_AUDIT_REMOTE:-origin}
command -v jq >/dev/null || die "jq is needed"
command -v "$gh_bin" >/dev/null || die "gh is needed ($gh_bin not found)"
git -C "$root" rev-parse --git-dir >/dev/null 2>&1 || die "$root is not a git checkout"
# shellcheck source=scripts/lib/eval-stamp.sh
. "$here/lib/eval-stamp.sh"

repo=${KIT_AUDIT_REPO:-}
if [ -z "$repo" ]; then
	url=$(git -C "$root" remote get-url "$remote" 2>/dev/null) || die "no remote named $remote"
	repo=$(printf '%s\n' "$url" | sed -n -E 's#^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)([^/]+/[^/]+)$#\2#p' | sed 's/\.git$//')
	[ -n "$repo" ] || die "cannot read <owner/name> from $remote ($url): set KIT_AUDIT_REPO"
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/kit-audit-claims.XXXXXX") || die "mktemp failed"
trap 'rm -rf "$tmp"' EXIT

"$gh_bin" pr view "$pr" --repo "$repo" \
	--json title,body,baseRefName,headRefName,headRefOid,isCrossRepository,statusCheckRollup \
	>"$tmp/pr.json" 2>"$tmp/gh.err" </dev/null || die "gh pr view $pr failed: $(cat "$tmp/gh.err")"
field() { jq -r "$1" "$tmp/pr.json"; }
title=$(field .title) || die "gh returned something that is not JSON"
base_name=$(field .baseRefName)
head_name=$(field .headRefName)
head=$(field .headRefOid)
fork=$(field .isCrossRepository)
case "$head" in ""|null) die "gh returned no head commit for PR $pr" ;; esac

git -C "$root" fetch -q "$remote" 2>"$tmp/fetch.err" || die "git fetch $remote failed: $(cat "$tmp/fetch.err")"
git -C "$root" fetch -q "$remote" "pull/$pr/head" 2>"$tmp/fetch.err" || die "git fetch $remote pull/$pr/head failed: $(cat "$tmp/fetch.err")"
fetched=$(git -C "$root" rev-parse FETCH_HEAD) || die "no FETCH_HEAD after the fetch"
base=$remote/$base_name
git -C "$root" rev-parse -q --verify "$base^{commit}" >/dev/null || die "no $base in this clone"

status=0
bad() { echo "  ✘ $*"; status=1; }
ok() { echo "  ✔ $*"; }

echo "PR $pr: $title"
if [ "$fetched" != "$head" ]; then
	echo "  ✘ the PR moved: gh says $head, pull/$pr/head is $fetched. Run this again."
	exit 1
fi
mb=$(git -C "$root" merge-base "$base" "$head") || die "no merge base of $base and $head"
echo "  head ${head:0:7} ($head_name), base $base, left it at ${mb:0:7}"
if [ "$fork" = true ]; then
	bad "from a fork: its branch is not on $remote, so fixes cannot be pushed there"
else
	ok "not a fork"
fi

echo "CI on ${head:0:7} (required: $REQUIRED_CHECK):"
jq -r '.statusCheckRollup // [] | .[]
	| [(.name // .context // "?"),
	   (if (.status // "") == "COMPLETED" or ((.status // "") == "" and (.conclusion // "") != "")
	    then (.conclusion // "?") else (.status // .state // "?") end)]
	| @tsv' "$tmp/pr.json" >"$tmp/checks.tsv" || die "cannot read the checks gh returned"
required_seen=0
while IFS=$(printf '\t') read -r name result; do
	[ -n "$name" ] || continue
	if [ "$name" = "$REQUIRED_CHECK" ]; then
		required_seen=1
		if [ "$result" = SUCCESS ]; then ok "$name: $result"; else bad "$name: $result"; fi
	else
		echo "  · $name: $result (not required)"
	fi
done <"$tmp/checks.tsv"
[ "$required_seen" = 1 ] || bad "$REQUIRED_CHECK: no run on this commit"

echo "Names (scan-terms.sh):"
scan() { # <label> <file>
	local rc
	"$here/scan-terms.sh" "$2" >"$tmp/scan.out" 2>&1; rc=$?
	case $rc in
		0) ok "$1" ;;
		1) bad "$1:"; sed 's/^/      /' "$tmp/scan.out" ;;
		*) cat "$tmp/scan.out" >&2; die "the names scan could not run on $1" ;;
	esac
}
git -C "$root" diff "$base...$head" >"$tmp/diff" || die "git diff failed"
git -C "$root" log -p --format='%an %ae %cn %ce%n%B' "$base..$head" >"$tmp/commits" || die "git log failed"
field .body >"$tmp/body"
printf '%s\n%s\n' "$title" "$head_name" >"$tmp/title"
scan "the diff" "$tmp/diff"
scan "every commit (message, identities, added lines)" "$tmp/commits"
scan "the body" "$tmp/body"
scan "the title and the branch name" "$tmp/title"

echo "Evals (stamps in this clone):"
stamps=$(cd "$root" && eval_stamp_dir) || die "cannot find the stamp directory"
suites=$(cd "$root" && eval_suites "$head")
for s in $suites; do
	id=$(cd "$root" && eval_content_id "$head" "$s") || die "cannot read suite $s at the head"
	if [ "$id" = "$(cd "$root" && eval_content_id "$mb" "$s" 2>/dev/null)" ]; then
		echo "  · $s: unchanged since the base"
	elif line=$(grep -h "^$id " "$stamps/$s" 2>/dev/null | tail -1) && [ -n "$line" ]; then
		ok "$s: stamped ${line#* }"
	else
		bad "$s: NO STAMP for the head (run on another machine, or not run)"
	fi
done

echo "Commits ($base..${head:0:7}), newest first:"
git -C "$root" log --format='%h%x09%ci%x09%s' "$base..$head" >"$tmp/log.tsv" || die "git log failed"
while IFS=$(printf '\t') read -r short when subject; do
	[ -n "$short" ] || continue
	if grep -qF -- "${short:0:7}" "$tmp/body"; then mark="named in the body"; else mark="NOT named in the body"; fi
	echo "  · $short ${when%% *} $subject [$mark]"
done <"$tmp/log.tsv"

if [ ${#touch_paths[@]} -gt 0 ]; then
	echo "A fix that edits these files costs:"
	dollars() { printf '%d.%02d' $(($1 / 100)) $(($1 % 100)); }
	count_cases() { git -C "$root" ls-tree -d --name-only "$head:$1/" 2>/dev/null | grep -c . || true; }
	: >"$tmp/cost" ; : >"$tmp/free"
	skill_edit=0
	for p in "${touch_paths[@]}"; do
		p=${p#./}
		case "$p" in
			plugins/*/CHANGELOG.md|plugins/*/.claude-plugin/plugin.json) echo "$p" >>"$tmp/free" ;;
			plugins/*/*)
				plugin=${p#plugins/}; plugin=${plugin%%/*}
				if git -C "$root" cat-file -e "$head:plugins/$plugin/evals" 2>/dev/null; then
					printf '%s\t%s\n' "$plugin" "$p" >>"$tmp/cost"
				else
					echo "$p" >>"$tmp/free"
				fi
				case "$p" in plugins/*/skills/*/SKILL.md) skill_edit=1 ;; esac ;;
			evals/*) printf '%s\t%s\n' cross-plugin "$p" >>"$tmp/cost" ;;
			*) echo "$p" >>"$tmp/free" ;;
		esac
	done
	cut -f1 "$tmp/cost" | LC_ALL=C sort -u >"$tmp/cost.suites"
	while read -r s; do
		if [ "$s" = cross-plugin ]; then n=$(count_cases evals); else n=$(count_cases "plugins/$s/evals"); fi
		files=$(awk -F'\t' -v s="$s" '$1 == s { printf "%s%s", sep, $2; sep = ", " }' "$tmp/cost")
		echo "  \$ $s: about \$$(dollars $((n * CASE_CENTS))) ($n cases): $files"
	done <"$tmp/cost.suites"
	if [ -s "$tmp/free" ]; then echo "  · no eval run: $(paste -sd, "$tmp/free" | sed 's/,/, /g')"; fi
	if [ "$skill_edit" = 1 ] && ! grep -q "^cross-plugin$(printf '\t')" "$tmp/cost"; then
		n=$(count_cases evals)
		echo "  · if a fix changes a skill's description line, cross-plugin too: about \$$(dollars $((n * CASE_CENTS))) ($n cases)"
	fi
	[ -s "$tmp/cost" ] || echo "  · no suite loses its stamp"
fi

exit $status
