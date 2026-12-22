#!/usr/bin/env bash
# The mechanical half of a kit PR audit (.claude/skills/kit-pr-audit), and an author's
# last look at their own PR (kit-pr-prep section 6): the checks that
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
#   - CI: each check on the head. The required one (Kit checks) must have passed, and
#     any other must have passed too, or been skipped where it's skipped on every PR
#     (Release tags): a job that was cancelled, is still waiting, or failed did not
#     run to a pass, required or not, and a PR that calls CI green over it is wrong.
#     Every run of a check is judged, with one exception: a cancelled run of a check that
#     isn't required, when a newer run of it exists (that one is judged). A failure is
#     never dropped: a manual run can pass where the PR's own run failed
#   - the names scan (scan-terms.sh) on the diff, on every commit (message, author and
#     committer, added lines), on the body, and on the title and branch name
#   - each eval suite: unchanged since the branch left its base, stamped for the head,
#     or no stamp. Stamps live in the clone that ran the evals: "no stamp" on a PR
#     built on another machine means "cannot be checked here"
#   - the commits, each marked by what the body says of it (outside an earlier "Audit
#     report" part, which names the commits an audit pushed). A drafted "Review
#     rounds" part (test-plan-draft.sh --reviews) names a round by its range and each
#     unread commit on a "- no round:" line. The first of these that holds is the
#     mark: on a "no round" line (whatever else the body says about it: the author
#     explains those commits in prose too), inside a range the body gives, mentioned
#     by its short hash, or not mentioned: no round or run in the test plan claims it
#   - beside each mark, what the author's own record of rounds says
#     (scripts/review-stamp.sh), when this clone has it: the record is in the clone
#     the reviews ran in, so an audit on another machine has only the body's word,
#     and the list says so
#   - with --touch: the suites that lose their stamp if a fix edits those files, and
#     about what each costs to run again (a quarter a case, three runs each). Paths,
#     with doubled slashes and "." segments dropped either way, are from the repo root
#     or absolute inside it; a directory counts as a file in it, and a path that is neither at
#     the head nor in the checkout is flagged (a new file, or a typo). package.json and
#     its lock file are flagged too: a new CLI pin needs every suite; so is
#     lib/eval-stamp.sh, whose content ids every stamp is matched by. "plugins" costs
#     every plugin's suite, and "." (the repo) every suite
#
# The body is read to scan it and to look for hashes, and printed only where the
# names scan finds a term in it (that line). The commit marks
# still pass on what the author claimed, so run this at the audit's claims step
# (kit-pr-audit section 3), after the diff has been read, not when the PR is fetched.
# The author runs it too, on their own PR once CI has finished (kit-pr-prep section
# 6), from the clone the evals ran in, and fixes what it marks before the audit (a ✘
# still there, such as a job cancelled in the queue and not yet rerun to a pass, is
# named in the body meanwhile).
# The stamps are compared with where the branch left the PR's base. The pre-push hook
# compares with the remote's default branch: the same thing, except for a stacked PR.
#
# Environment (for the tests, mostly):
#   KIT_AUDIT_GH      the gh to run (default: gh on PATH)
#   KIT_AUDIT_REMOTE  the remote the PR targets (default: origin)
#   KIT_AUDIT_REPO    its <owner/name> (default: read from the remote URL)
#   KIT_EVAL_STAMPS, KIT_REVIEW_STAMPS, FORBIDDEN_TERMS_FILE   as in lib/eval-stamp.sh,
#                     review-stamp.sh, and scan-terms.sh
#
# Exit: 0 every check held, 1 something needs a look (each marked ✘), 2 the checks
# could not run (bad arguments, no gh or jq, a failed fetch, a scan that could not run).
set -uo pipefail

REQUIRED_CHECK="Kit checks"
# Skipped on every PR by its own condition (it tags releases on main): a skip of any
# other check is a job that didn't run.
ALWAYS_SKIPPED="Release tags"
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
# --touch paths, made relative to the repo root: one read wrong would be called free.
root_phys=$(cd "$root" && pwd -P)
touch_rel=()
for p in ${touch_paths[@]+"${touch_paths[@]}"}; do
	given=$p
	# Doubled slashes and "." segments name the same file, relative or absolute:
	# left in, "plugins//x" reads as no plugin at all, and is called free.
	p=$(printf '%s\n' "$p" | sed -e 's#//*#/#g' -e ':a' -e 's#/\./#/#' -e 'ta' -e 's#/\.$##')
	case "$p" in /*)
		# Symlinked parents (macOS temp paths) still match.
		if d=$(cd "$(dirname "$p")" 2>/dev/null && pwd -P); then p=$d/$(basename "$p"); fi
		case "$p" in
			"$root_phys"|"$root") p=. ;;
			"$root_phys"/*) p=${p#"$root_phys"/} ;;
			"$root"/*) p=${p#"$root"/} ;;
			*) die "--touch: $given is outside this repo ($root)" ;;
		esac ;;
	esac
	while [ "${p#./}" != "$p" ]; do p=${p#./}; done
	p=${p%/}
	[ -n "$p" ] || p=.   # "./" and the like: the whole repo
	case "/$p/" in *"/../"*) die "--touch: give paths from the repo root, without '..': $given" ;; esac
	touch_rel+=("$p")
done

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
# gh gives a run with no start time the year 0001: it cannot be put in order, so it is judged.
jq -r --arg required "$REQUIRED_CHECK" '[.statusCheckRollup // [] | .[]
	| {key: [(.workflowName // ""), (.name // .context // "?")],
	   name: (.name // .context // "?"),
	   result: (if (.status // "") == "COMPLETED" or ((.status // "") == "" and (.conclusion // "") != "")
	            then (.conclusion // "?") else (.status // .state // "?") end),
	   start: (.startedAt // "")}] as $all
	| $all[] | . as $c
	| ([$all[] | select(.key == $c.key and .start > $c.start)] | length > 0) as $rerun
	| select((.result == "CANCELLED" and .name != $required and .start > "0002" and $rerun) | not)
	| [.name, .result] | @tsv' "$tmp/pr.json" >"$tmp/checks.tsv" || die "cannot read the checks gh returned"
required_seen=0
while IFS=$(printf '\t') read -r name result; do
	[ -n "$name" ] || continue
	if [ "$name" = "$REQUIRED_CHECK" ]; then
		required_seen=1
		if [ "$result" = SUCCESS ]; then ok "$name: $result"; else bad "$name: $result"; fi
	elif [ "$result" = SUCCESS ]; then
		echo "  · $name: $result (not required)"
	elif [ "$result" = SKIPPED ] && [ "$name" = "$ALWAYS_SKIPPED" ]; then
		echo "  · $name: $result (not required; skipped on every PR)"
	else
		bad "$name: $result (not required, but it did not run to a pass: the PR's CI line must name it)"
	fi
done <"$tmp/checks.tsv"
[ "$required_seen" = 1 ] || bad "$REQUIRED_CHECK: no run on this commit"

echo "Names (scan-terms.sh):"
scan() { # <label> <file>
	local rc
	"$here/scan-terms.sh" "$2" >"$tmp/scan.out" 2>&1; rc=$?
	case $rc in
		0) ok "$1" ;;
		1) bad "$1:"; sed -e "s#^$tmp/##" -e 's/^/      /' "$tmp/scan.out" ;;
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
# eval_suite_states is the comparison the pre-push hook and run-evals.sh --unstamped
# make, here for the PR's head against where it left the PR's base.
states=$(cd "$root" && eval_suite_states "$head" "$stamps" "$mb") || die "cannot read the suites at the head"
while IFS=$(printf '\t') read -r s state _ stamp; do
	[ -n "$s" ] || continue
	case "$state" in
		unchanged) echo "  · $s: unchanged since the base" ;;
		stamped) ok "$s: stamped $stamp" ;;
		unstamped) bad "$s: NO STAMP for the head (run on another machine, or not run)" ;;
		*) die "cannot read suite $s at the head" ;;
	esac
done <<<"$states"

echo "Commits ($base..${head:0:7}), newest first:"
# The record of review rounds, when the reviews ran in this clone (any worktree of it).
recorded=0
if [ ! -x "$here/review-stamp.sh" ]; then
	echo "  · no scripts/review-stamp.sh beside this script to read the record of review rounds with: marked by what the body says"
elif ! (cd "$root" && "$here/review-stamp.sh" --list "$base" "$head" "$head_name") >"$tmp/rounds" 2>"$tmp/rounds.err"; then
	bad "the record of review rounds couldn't be read: $(cat "$tmp/rounds.err")"
elif grep -q '^  round [0-9]' "$tmp/rounds"; then
	recorded=1
	echo "  · marked by what the body says, then by this clone's record of review rounds (scripts/review-stamp.sh; a repeat round recorded on a branch of another name isn't shown, so the author's numbers may differ):"
	grep '^  round [0-9]' "$tmp/rounds" | sed 's/^/    /'
else
	echo "  · no review round on record in this clone for these commits (scripts/review-stamp.sh; the author's may be in another): marked by what the body says"
fi
git -C "$root" log --format='%h%x09%ci%x09%s' "$base..$head" >"$tmp/log.tsv" || die "git log failed"
# An earlier audit's report names the commits that audit pushed: not the author's claim.
awk '/^#+ *Audit report/ { skip = 1; next } skip && /^## / { skip = 0 } !skip' "$tmp/body" >"$tmp/body.claims"
# A drafted "- no round: `<hash>` …" line names a commit to say nothing read it.
grep -v '^- no round: ' "$tmp/body.claims" >"$tmp/body.read" || true
grep -oE '[0-9a-f]{7,40}\.\.\.[0-9a-f]{7,40}' "$tmp/body.read" >"$tmp/ranges" || true
# A range starts after its left side: naming it there doesn't say that commit was read.
sed -E 's/[0-9a-f]{7,40}\.\.\.//g' "$tmp/body.read" >"$tmp/body.mentions"
in_range() { # <commit>: inside a range the body gives, ends that are commits here only
	local c=$1 r a b
	while IFS= read -r r; do
		a=${r%%...*} b=${r#*...}
		if ! git -C "$root" cat-file -e "$a^{commit}" 2>/dev/null || ! git -C "$root" cat-file -e "$b^{commit}" 2>/dev/null; then continue; fi
		if git -C "$root" merge-base --is-ancestor "$c" "$b" 2>/dev/null && ! git -C "$root" merge-base --is-ancestor "$c" "$a" 2>/dev/null; then return 0; fi
	done <"$tmp/ranges"
	return 1
}
while IFS=$(printf '\t') read -r short when subject; do
	[ -n "$short" ] || continue
	if grep -Eq -- "^- no round: \`?${short:0:7}" "$tmp/body.claims"; then mark="NOT read by a round, the body says"
	elif in_range "$short"; then mark="in a range the body gives"
	elif grep -Eq -- "(^|[^0-9a-f])${short:0:7}" "$tmp/body.mentions"; then mark="mentioned in the body"
	else mark="NOT mentioned in the body"; fi
	if [ "$recorded" -eq 1 ]; then
		round=$(sed -n -E "s/^  $short (no round|round [0-9]+)  .*/\\1/p" "$tmp/rounds")
		mark="$mark; on record: ${round:-not listed}"
	fi
	echo "  · $short ${when% *} $subject [$mark]"
done <"$tmp/log.tsv"

if [ ${#touch_rel[@]} -gt 0 ]; then
	echo "A fix that edits these files costs:"
	dollars() { printf '%d.%02d' $(($1 / 100)) $(($1 % 100)); }
	count_cases() { git -C "$root" ls-tree -d --name-only "$head:$1/" 2>/dev/null | grep -c . || true; }
	: >"$tmp/cost" ; : >"$tmp/free"
	all_cases() { # every suite at the head
		local n s
		n=$(count_cases evals)
		for s in $(cd "$root" && eval_suites "$head"); do
			[ "$s" = cross-plugin ] || n=$((n + $(count_cases "plugins/$s/evals")))
		done
		echo "$n"
	}
	skill_edit=0 pin_edit=0 stamp_edit=0
	: >"$tmp/missing"
	for p in "${touch_rel[@]}"; do
		if ! git -C "$root" cat-file -e "$head:$p" 2>/dev/null && [ ! -e "$root/$p" ]; then echo "$p" >>"$tmp/missing"; fi
		case "$p" in
			.|plugins)
				# The whole repo, or every plugin: each suite under it.
				for s in $(cd "$root" && eval_suites "$head"); do
					[ "$p" = plugins ] && [ "$s" = cross-plugin ] && continue
					printf '%s\t%s\n' "$s" "$p" >>"$tmp/cost"
				done
				skill_edit=1 ;;
			plugins/?*)
				rest=${p#plugins/}; plugin=${rest%%/*}
				case "$rest" in */*) rest=${rest#*/} ;; *) rest="" ;; esac
				if [ "$rest" = CHANGELOG.md ] || [ "$rest" = .claude-plugin/plugin.json ]; then
					echo "$p" >>"$tmp/free"
				elif git -C "$root" cat-file -e "$head:plugins/$plugin/evals" 2>/dev/null; then
					printf '%s\t%s\n' "$plugin" "$p" >>"$tmp/cost"
				else
					echo "$p" >>"$tmp/free"
				fi
				case "$rest" in ""|skills|skills/*) skill_edit=1 ;; esac ;;
			evals|evals/*) printf '%s\t%s\n' cross-plugin "$p" >>"$tmp/cost" ;;
			package.json|package-lock.json) pin_edit=1; echo "$p" >>"$tmp/free" ;;
			scripts|scripts/lib|scripts/lib/eval-stamp.sh) stamp_edit=1; echo "$p" >>"$tmp/free" ;;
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
	if [ -s "$tmp/missing" ]; then
		echo "  ⚠ not at the head or in this checkout, so costed by the path alone (a new file, or a typo?): $(paste -sd, "$tmp/missing" | sed 's/,/, /g')"
	fi
	if [ "$pin_edit" = 1 ]; then
		n=$(all_cases)
		echo "  \$ if a fix changes the pinned CLI, every suite: about \$$(dollars $((n * CASE_CENTS))) ($n cases)"
	fi
	if [ "$stamp_edit" = 1 ]; then
		n=$(all_cases)
		echo "  \$ if a fix changes how eval_content_id hashes, every stamp stops matching: about \$$(dollars $((n * CASE_CENTS))) ($n cases)"
	fi
fi

exit $status
