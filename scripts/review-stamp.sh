#!/usr/bin/env bash
# A record of what each /code-review round read, so a PR's list of rounds, and of the
# commits no round read, comes from a file and not from memory (kit-dev:work-step
# step 6 owns the rule; CLAUDE.md, "Before opening a PR", step 4).
#
# Usage:
#   scripts/review-stamp.sh --record <level> <range>   # after a round has returned
#   scripts/review-stamp.sh --list [<base> [<tip> [<branch>]]]   # each commit, and the round that read it
#   scripts/review-stamp.sh --unread <base> <tip>      # for the pre-push hook
#
# --record  <level> is the round's (low, medium, high, xhigh, max, ultra) and <range> is
#           what it was given: <a>...<b> (read from where b left a, as /code-review
#           reads it) or <a>..<b>. It's read now: record before any fix is committed, or
#           name the last commit the round read. It writes one line: the branch, the commit the round
#           ended at, the commit it started after, the level, and the date. The branch
#           is the range's right side when that is a local branch (a round given
#           origin/main...<branch> from another checkout), else the one checked out.
#           **The record is the author's word**: nothing can see that /code-review ran,
#           or what it found. It replaces a list written by hand, not the audit.
# --list    the rounds that read a commit listed here (another branch's round only
#           when no earlier one had read it), numbered in the order they
#           were recorded, then every commit of <base>..<tip>, oldest first, with the
#           round that read it or "no round" and, for those, the files it touches.
#           <tip> defaults to HEAD, and <branch>, whose own rounds are all shown, to the
#           one checked out (scripts/audit-claims.sh gives a PR's head and its branch:
#           a commit id alone says neither), and
#           <base> to where HEAD left origin's default branch: for a stacked
#           branch that takes in the parent's commits too, so name the parent. A commit
#           counts as read when it is in some recorded range, whichever branch the
#           record names: a rebase or an amend gives it a new id, and no round read that.
#           Save the output for scripts/test-plan-draft.sh --reviews.
# --unread  the commits of <base>..<tip> that change a file under scripts/, plugins/,
#           or .claude/ and are in no recorded range, one per line ("<short id>
#           <subject>"). A merge git made by itself is left out: what it brings in was
#           the other branch's to review. One whose result isn't git's own (a conflict
#           resolved by hand, an edit added) is named when the difference is in those
#           directories. One of more than two parents, which git can't make again to
#           compare, is named when it brings in a change to them. Before git 2.35 (no --remerge-diff) every merge is
#           named: which ones were resolved by hand can't be told there.
#
# The records are in the clone's git directory (kit-review-stamps/rounds, beside the
# eval stamps), so every worktree of the clone shares them, nothing needs ignoring, and
# another clone has none: scripts/audit-claims.sh reads them when the audit runs in
# the clone the reviews ran in, and says so when there are none.
# KIT_REVIEW_STAMPS moves the directory (the tests do). REVIEW_STAMP_TODAY sets the
# date (YYYY-MM-DD) a record gets, and the script says when it's in use.
#
# Exit: 0 done; 2 a bad argument, a range or base that names no commit, a record file
# it can't read or write, or not a git repository.
set -uo pipefail
export LC_ALL=C

die() { echo "✘ review-stamp: $*" >&2; exit 2; }
usage() {
	echo "usage: review-stamp.sh --record <level> <range> | --list [<base> [<tip> [<branch>]]] | --unread <base> <tip>" >&2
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
nl='
'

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

# valid_records: each record whose two commits are in this clone, as "<n> TAB <its
# line>", <n> being its line in the file.
valid_records() {
	local ids types
	[ -n "$records" ] || return 0
	ids=$(printf '%s\n' "$records" | awk -F '\t' 'NF >= 3 { print $2; print $3 }')
	[ -n "$ids" ] || return 0
	types=$(printf '%s\n' "$ids" | git cat-file --batch-check='%(objectname) %(objecttype)') || return 1
	{ printf '%s\n' "$types"; echo '='; printf '%s\n' "$records"; } | awk '
		!body && $0 == "=" { body = 1; FS = "\t"; next }
		!body { if ($2 == "commit") ok[$1] = 1; next }
		{ n++; if (split($0, f, "\t") >= 3 && (f[2] in ok) && (f[3] in ok)) print n "\t" $0 }'
}

# reads <base> <tip> <valid records>: "<commit> <n>" for each commit of <base>..<tip>
# that record <n>'s range holds, in the records' order. A range holds a commit its end
# reaches and its start doesn't. One git call draws the history above <base> for every
# record at once: nothing removes old records, and a git call for each commit and each
# record made a push wait longer with every round ever recorded. (A path from a
# record's end down to a listed commit never passes through <base>'s own history.)
reads() {
	local base=$1 tip=$2 rows=$3 list graph
	[ -n "$rows" ] || return 0
	list=$(git rev-list "$base..$tip") || return 1
	graph=$({ printf '%s\n' "$rows" | awk -F '\t' '{ print $3; print $4 }'; printf '%s\n^%s\n' "$tip" "$base"; } \
		| git rev-list --parents --stdin) || return 1
	{ printf '%s\n' "$list" | sed 's/^/L /'; printf '%s\n' "$graph" | sed 's/^/G /'
		printf '%s\n' "$rows" | awk -F '\t' '{ print "R", $1, $3, $4 }'; } | awk '
		function reach(from, seen,    stack, top, c, k, i, p) {
			split("", seen); if (!(from in up)) return
			top = 1; stack[1] = from; seen[from] = 1
			while (top > 0) {
				c = stack[top--]; k = split(up[c], p, " ")
				for (i = 1; i <= k; i++) if ((p[i] in up) && !(p[i] in seen)) { seen[p[i]] = 1; stack[++top] = p[i] }
			}
		}
		$1 == "L" && NF == 2 { listed[$2] = 1; next }
		$1 == "G" && NF >= 2 { c = $2; $1 = ""; $2 = ""; up[c] = $0; next }
		$1 == "R" { reach($3, e); reach($4, s); for (c in e) if ((c in listed) && !(c in s)) print c, $2 }'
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
	[ $# -le 3 ] || usage
	tip=${2:-HEAD}
	head=$(commit_of "$tip") || die "'$tip' names no commit"
	if [ $# -ge 1 ]; then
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
	if [ -n "${3:-}" ]; then
		name=$3
	elif [ "$tip" = HEAD ]; then
		name=$(git symbolic-ref -q --short HEAD 2>/dev/null) || name="(detached)"
	else
		name=$tip
	fi
	echo "Review rounds on $name ($(git rev-parse --short "$base")..$(git rev-parse --short "$head")):"
	# A commit is read when any record's range holds it (as --unread decides it), so a
	# round whose last commit was amended or dropped since still counts for the rest.
	# The rounds shown, and numbered, are the ones that read a commit listed here; a
	# commit two rounds read is labelled with the earlier one.
	valid=$(valid_records) || die "can't look up the recorded commits"
	list=$(git rev-list --reverse "$base..$head") || die "can't list $base..$head"
	held=$(reads "$base" "$head" "$valid") || die "can't compare the records with $base..$head"
	first=$(awk 'NF == 2 && !($1 in r) { r[$1] = $2; print }' <<<"$held") || die "can't read the records"
	k=0 map=" "
	while IFS=$tab read -r n b e s lvl day; do
		[ -n "$n" ] || continue
		# Shown when it was the first to read a listed commit, or when it is this
		# branch's own and its range holds one an earlier round read too. Another
		# branch's round over the same commits (a stacked child's) isn't this one's.
		from=$first
		[ "$b" != "$name" ] || from=$held
		awk -v n="$n" '$2 == n { hit = 1 } END { exit !hit }' <<<"$from" || continue
		k=$((k + 1)); map="$map$n=$k "
		echo "  round $k: $lvl $(git rev-parse --short "$s")...$(git rev-parse --short "$e") ($day)"
	done <<<"$valid"
	[ "$k" -gt 0 ] || echo "  (none recorded)"
	echo "Commits:"
	total=0 unread=0
	for c in $list; do
		r=$(awk -v c="$c" '$1 == c { print $2 }' <<<"$first")
		total=$((total + 1))
		subject=$(git log -1 --format=%s "$c")
		if [ -n "$r" ]; then
			shown=${map#* "$r"=}; shown=${shown%% *}
			echo "  $(git rev-parse --short "$c") round $shown  $subject"
		else
			unread=$((unread + 1))
			echo "  $(git rev-parse --short "$c") no round  $subject"
			touched=$(git show --format= --name-only --diff-merges=first-parent "$c" | paste -sd, - | sed 's/,/, /g')
			echo "      touches: ${touched:-(nothing)}"
		fi
	done
	echo "$total commit(s), $unread read by no round"
	;;
--unread)
	[ $# -eq 2 ] || usage
	base=$(commit_of "$1") || die "'$1' names no commit"
	tip=$(commit_of "$2") || die "'$2' names no commit"
	load_records
	# From the top of the checkout, with plain paths: a path is read from where git
	# runs, and ":(top)" is taken as a file's name under GIT_LITERAL_PATHSPECS.
	top=$(git rev-parse --show-toplevel 2>/dev/null) || die "--unread needs a checkout (no working tree here)"
	# --full-history: without it, git follows only the side of a merge that holds the
	# same files, and a commit on the other side goes unnamed.
	list=$(git -C "$top" rev-list --reverse --full-history --no-merges "$base..$tip" -- scripts plugins .claude) || die "can't list $base..$tip"
	merges=$(git rev-list --reverse --merges --parents "$base..$tip") || die "can't list the merges of $base..$tip"
	while read -r c p1 _ more; do
		[ -n "$c" ] || continue
		if [ -z "$more" ]; then
			# A git with no --remerge-diff can't tell: name the merge, don't pass it.
			own=$(git -C "$top" show --remerge-diff --format= --name-only "$c" -- scripts plugins .claude 2>/dev/null) || own="can't tell"
		else
			# git 2.56 has only a "Skipping" warning on stdout for these: don't rest on it.
			own=$(git -C "$top" diff-tree -r --name-only "$p1" "$c" -- scripts plugins .claude) || die "can't read merge $(git rev-parse --short "$c")"
		fi
		[ -z "$own" ] || list="$list $c"
	done <<<"$merges"
	valid=$(valid_records) || die "can't look up the recorded commits"
	held=$(reads "$base" "$tip" "$valid") || die "can't compare the records with $base..$tip"
	for c in $list; do
		case "$nl$held" in *"$nl$c "*) continue ;; esac
		echo "$(git rev-parse --short "$c") $(git log -1 --format=%s "$c")"
	done
	;;
-h|--help) sed -n '2,/^set -uo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
*) echo "✘ review-stamp: unknown argument: $mode" >&2; usage ;;
esac
exit 0
