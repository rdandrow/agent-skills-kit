#!/usr/bin/env bash
# A record of what each /code-review round read, so a PR's list of rounds, and of the
# commits no round read, comes from a file and not from memory (kit-dev:work-step
# step 6 owns the rule; CLAUDE.md, "Before opening a PR", step 4).
#
# Usage:
#   scripts/review-stamp.sh --record <level> <range>   # after a round has returned
#   scripts/review-stamp.sh --list [<base>]            # each commit, and the round that read it
#   scripts/review-stamp.sh --unread <base> <tip>      # for the pre-push hook
#
# --record  <level> is the round's (low, medium, high, xhigh, max, ultra) and <range> is
#           what it was given: <a>...<b> (read from where b left a, as /code-review
#           reads it) or <a>..<b>. It writes one line: the branch, the commit the round
#           ended at, the commit it started after, the level, and the date. The branch
#           is the range's right side when that is a local branch (a round given
#           origin/main...<branch> from another checkout), else the one checked out.
#           **The record is the author's word**: nothing can see that /code-review ran,
#           or what it found. It replaces a list written by hand, not the audit.
# --list    the rounds that read a commit listed here (another branch's round only
#           when no earlier one had read it), numbered in the order they
#           were recorded, then every commit of <base>..HEAD, oldest first, with the
#           round that read it or "no round" and, for those, the files it touches.
#           <base> defaults to where HEAD left origin's default branch: for a stacked
#           branch that takes in the parent's commits too, so name the parent. A commit
#           counts as read when it is in some recorded range, whichever branch the
#           record names: a rebase or an amend gives it a new id, and no round read that.
#           Save the output for scripts/test-plan-draft.sh --reviews.
# --unread  the commits of <base>..<tip> that change a file under scripts/, plugins/,
#           or .claude/ and are in no recorded range, one per line ("<short id>
#           <subject>"). Merges are left out: what a merge brings in was the other
#           branch's to review.
#
# The records are in the clone's git directory (kit-review-stamps/rounds, beside the
# eval stamps), so every worktree of the clone shares them, nothing needs ignoring, and
# another clone has none: scripts/audit-claims.sh can't read an author's, and says so.
# KIT_REVIEW_STAMPS moves the directory (the tests do). REVIEW_STAMP_TODAY sets the
# date (YYYY-MM-DD) a record gets, and the script says when it's in use.
#
# Exit: 0 done; 2 a bad argument, a range or base that names no commit, a record file
# it can't read or write, or not a git repository.
set -uo pipefail
export LC_ALL=C

die() { echo "✘ review-stamp: $*" >&2; exit 2; }
usage() {
	echo "usage: review-stamp.sh --record <level> <range> | --list [<base>] | --unread <base> <tip>" >&2
	exit 2
}

git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"
if [ -n "${KIT_REVIEW_STAMPS:-}" ]; then
	dir=$KIT_REVIEW_STAMPS
else
	common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || die "can't find the git directory"
	dir=$common/kit-review-stamps
fi
file=$dir/rounds
tab=$(printf '\t')

commit_of() { git rev-parse -q --verify "$1^{commit}" 2>/dev/null; }

# The records: <branch> TAB <end> TAB <start> TAB <level> TAB <date>, oldest first.
# A file that is there and can't be read stops the run: "no round" must not be the
# answer when the rounds couldn't be looked up.
records=""
load_records() {
	[ -e "$file" ] || return 0
	if [ ! -f "$file" ] || [ ! -r "$file" ]; then die "can't read $file"; fi
	records=$(cat "$file") || die "can't read $file"
}

# round_of <commit> <rounds: "n end start" per line>: the number of the first round
# whose range holds the commit, or nothing.
round_of() {
	local c=$1 n e s
	while read -r n e s; do
		[ -n "$n" ] || continue
		if git merge-base --is-ancestor "$c" "$e" 2>/dev/null && ! git merge-base --is-ancestor "$c" "$s" 2>/dev/null; then
			echo "$n"; return 0
		fi
	done <<<"$2"
	return 0
}

# every_range: each record as "n end start", whether or not it ends on this branch.
every_range() {
	local n=0 b e s rest
	while IFS=$tab read -r b e s rest; do
		[ -n "$e" ] || continue
		if ! git cat-file -e "$e^{commit}" 2>/dev/null || ! git cat-file -e "$s^{commit}" 2>/dev/null; then continue; fi
		n=$((n + 1)); echo "$n $e $s"
	done <<<"$records"
}

[ $# -ge 1 ] || usage
mode=$1; shift
case $mode in
--record)
	[ $# -eq 2 ] || usage
	level=$1 range=$2
	case $level in low|medium|high|xhigh|max|ultra) ;; *) die "unknown level '$level' (low, medium, high, xhigh, max, ultra)" ;; esac
	case $range in
		*...*) left=${range%%...*} right=${range#*...} three=1 ;;
		*..*) left=${range%%..*} right=${range#*..} three=0 ;;
		*) die "'$range' isn't a range: give <a>...<b>, as the round was given it" ;;
	esac
	[ -n "$left" ] && [ -n "$right" ] || die "'$range' needs a commit on both sides"
	a=$(commit_of "$left") || die "'$left' names no commit"
	end=$(commit_of "$right") || die "'$right' names no commit"
	if [ "$three" -eq 1 ]; then
		start=$(git merge-base "$a" "$end" 2>/dev/null) || die "'$left' and '$right' share no history"
	else
		start=$a
	fi
	[ "$start" != "$end" ] || die "'$range' holds no commit: nothing was reviewed"
	git merge-base --is-ancestor "$start" "$end" 2>/dev/null || die "'$left' isn't behind '$right': the range holds none of its commits"
	if git show-ref --verify -q "refs/heads/$right"; then
		branch=$right
	else
		branch=$(git symbolic-ref -q --short HEAD 2>/dev/null) || branch="(detached)"
	fi
	if [ -n "${REVIEW_STAMP_TODAY:-}" ]; then
		case $REVIEW_STAMP_TODAY in
			[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
			*) die "REVIEW_STAMP_TODAY must be YYYY-MM-DD: $REVIEW_STAMP_TODAY" ;;
		esac
		today=$REVIEW_STAMP_TODAY
		echo "ℹ review-stamp: the date is REVIEW_STAMP_TODAY ($today)" >&2
	else
		today=$(date +%Y-%m-%d)
	fi
	mkdir -p "$dir" 2>/dev/null || die "can't create $dir"
	printf '%s\t%s\t%s\t%s\t%s\n' "$branch" "$end" "$start" "$level" "$today" >>"$file" 2>/dev/null \
		|| die "can't write $file"
	n=$(($(git rev-list --count "$start..$end")))
	echo "✔ review-stamp: recorded a $level round on $branch: $(git rev-parse --short "$start")...$(git rev-parse --short "$end") ($n commit(s))"
	;;
--list)
	[ $# -le 1 ] || usage
	head=$(commit_of HEAD) || die "HEAD names no commit"
	if [ $# -eq 1 ]; then
		base=$(commit_of "$1") || die "'$1' names no commit"
	else
		ref=$(git symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null) || ref=""
		base=""
		for b in "$ref" refs/remotes/origin/main refs/remotes/origin/master; do
			if [ -z "$b" ] || ! git rev-parse -q --verify "$b^{commit}" >/dev/null 2>&1; then continue; fi
			if base=$(git merge-base "$head" "$b" 2>/dev/null); then break; fi
			base=""
		done
		[ -n "$base" ] || die "no default branch on origin to compare with: name the base (--list <base>)"
	fi
	load_records
	name=$(git symbolic-ref -q --short HEAD 2>/dev/null) || name="(detached)"
	echo "Review rounds on $name ($(git rev-parse --short "$base")..$(git rev-parse --short "$head")):"
	# A commit is read when any record's range holds it (as --unread decides it), so a
	# round whose last commit was amended or dropped since still counts for the rest.
	# The rounds shown, and numbered, are the ones that read a commit listed here; a
	# commit two rounds read is labelled with the earlier one.
	all=$(every_range)
	list=$(git rev-list --reverse "$base..$head") || die "can't list $base..$head"
	rows="" used=" "
	for c in $list; do
		r=$(round_of "$c" "$all")
		rows="$rows$c ${r:-0}
"
		[ -z "$r" ] || used="$used$r "
	done
	n=0 k=0 map=" "
	while IFS=$tab read -r b e s lvl day; do
		[ -n "$e" ] || continue
		if ! git cat-file -e "$e^{commit}" 2>/dev/null || ! git cat-file -e "$s^{commit}" 2>/dev/null; then continue; fi
		n=$((n + 1))
		# Shown when it was the first to read a listed commit, or when it is this
		# branch's own and its range holds one an earlier round read too. Another
		# branch's round over the same commits (a stacked child's) isn't this one's.
		holds=0
		case $used in *" $n "*) holds=1 ;; esac
		if [ "$holds" -eq 0 ] && [ "$b" = "$name" ]; then
			for c in $list; do
				if [ -n "$(round_of "$c" "1 $e $s")" ]; then holds=1; break; fi
			done
		fi
		[ "$holds" -eq 1 ] || continue
		k=$((k + 1)); map="$map$n=$k "
		echo "  round $k: $lvl $(git rev-parse --short "$s")...$(git rev-parse --short "$e") ($day)"
	done <<<"$records"
	[ "$k" -gt 0 ] || echo "  (none recorded)"
	echo "Commits:"
	total=0 unread=0
	while read -r c r; do
		[ -n "$c" ] || continue
		total=$((total + 1))
		subject=$(git log -1 --format=%s "$c")
		if [ "$r" != 0 ]; then
			shown=${map#* "$r"=}; shown=${shown%% *}
			echo "  $(git rev-parse --short "$c") round $shown  $subject"
		else
			unread=$((unread + 1))
			echo "  $(git rev-parse --short "$c") no round  $subject"
			touched=$(git show --format= --name-only --diff-merges=first-parent "$c" | paste -sd, - | sed 's/,/, /g')
			echo "      touches: ${touched:-(nothing)}"
		fi
	done <<<"$rows"
	echo "$total commit(s), $unread read by no round"
	;;
--unread)
	[ $# -eq 2 ] || usage
	base=$(commit_of "$1") || die "'$1' names no commit"
	tip=$(commit_of "$2") || die "'$2' names no commit"
	load_records
	ranges=$(every_range)
	# From the top of the checkout, with plain paths: a path is read from where git
	# runs, and ":(top)" is taken as a file's name under GIT_LITERAL_PATHSPECS.
	top=$(git rev-parse --show-toplevel 2>/dev/null) || die "--unread needs a checkout (no working tree here)"
	list=$(git -C "$top" rev-list --reverse --no-merges "$base..$tip" -- scripts plugins .claude) || die "can't list $base..$tip"
	for c in $list; do
		[ -z "$(round_of "$c" "$ranges")" ] || continue
		echo "$(git rev-parse --short "$c") $(git log -1 --format=%s "$c")"
	done
	;;
-h|--help) sed -n '2,/^set -uo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
*) echo "✘ review-stamp: unknown argument: $mode" >&2; usage ;;
esac
exit 0
