#!/usr/bin/env bash
# Read the Kit candidates section of a project profile (the format is in the comment
# under that heading in plugins/kit-dev/skills/project-profile/template.md).
#
#   kit-candidates.sh parse < profile.md          # one TAB-separated row per line
#   kit-candidates.sh diff <old.tsv> <new.tsv>    # what a harvest should look at
#
# parse prints, for each line of the section (outside its <!-- --> comment):
#   KC   <TAB> <id> <TAB> <status> <TAB> <date> <TAB> <target> <TAB> <lesson>
#   OLD  <TAB> -    <TAB> -        <TAB> <date> <TAB> <target> <TAB> <lesson>   (no ID yet)
#   BAD  <TAB> -    <TAB> -        <TAB> -      <TAB> -        <TAB> <the line as written>
# A line that starts with spaces continues the one above it. "none yet" and blank
# lines are skipped. A KC line whose status isn't one of open, covered kit#<n>,
# deferred, or declined is BAD. TABs inside a line become spaces.
#
# diff compares two parse outputs (an earlier version of the profile, then the newest)
# and prints, for a harvest to read:
#   NEW      a KC or older-format line that wasn't there before
#   CHANGED  an open KC line whose lesson changed, or that went back to open; or a
#            deferred line whose lesson changed (deferred lines keep their evidence,
#            so a change is new evidence)
#   DUP      an ID used by more than one line (two branches added one at once)
#   BAD      every malformed line, whether or not it's new
# Not reported, because they're a harvest's report being applied: a covered or
# declined line whose text changed (it shrank), a line whose status moved from open to
# a decided one, and a decided line that just got its ID in place of an older-format
# line with the same date and target. Each output
# row is TAB-separated: <kind> <id or "-"> <status> <date> <target> <lesson>.
#
# Exit: 0 (rows may or may not be printed), 2 bad usage or unreadable input.
set -uo pipefail

usage() { echo "usage: kit-candidates.sh parse < profile.md | diff <old.tsv> <new.tsv>" >&2; exit 2; }

case "${1:-}" in
	parse)
		[ $# -eq 1 ] || usage
		awk '
		function flush() {
			if (cur == "") return
			gsub(/\t/, " ", cur)
			if (match(cur, /^- KC-[0-9]+ \[[^]]*\] [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] \([^)]*\): /)) {
				rest = cur; sub(/^- KC-/, "", rest)
				id = rest; sub(/ .*/, "", id)
				st = rest; sub(/^[0-9]+ \[/, "", st); sub(/\].*/, "", st)
				dt = rest; sub(/^[^]]*\] /, "", dt); dt = substr(dt, 1, 10)
				tg = rest; sub(/^[^]]*\] [0-9-]+ \(/, "", tg); sub(/\): .*/, "", tg)
				ls = rest; sub(/^[^]]*\] [0-9-]+ \([^)]*\): /, "", ls)
				if (st ~ /^(open|deferred|declined|covered kit#[0-9]+)$/)
					printf "KC\tKC-%s\t%s\t%s\t%s\t%s\n", id, st, dt, tg, ls
				else
					printf "BAD\t-\t-\t-\t-\t%s\n", cur
			} else if (match(cur, /^- [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] \([^)]*\): /)) {
				dt = substr(cur, 3, 10)
				tg = cur; sub(/^- [0-9-]+ \(/, "", tg); sub(/\): .*/, "", tg)
				ls = cur; sub(/^- [0-9-]+ \([^)]*\): /, "", ls)
				printf "OLD\t-\t-\t%s\t%s\t%s\n", dt, tg, ls
			} else {
				printf "BAD\t-\t-\t-\t-\t%s\n", cur
			}
			cur = ""
		}
		/^## / { if (in_sec) { flush(); in_sec = 0 } }
		/^## Kit candidates[ \t]*$/ { in_sec = 1; in_com = 0; next }
		!in_sec { next }
		in_com { if ($0 ~ /-->/) in_com = 0; next }
		/^[ \t]*<!--/ { flush(); if ($0 !~ /-->/) in_com = 1; next }
		/^[ \t]*$/ { flush(); next }
		/^[ \t]*none yet[ \t.]*$/ { flush(); next }
		/^[ \t]+/ { if (cur != "") { t = $0; sub(/^[ \t]+/, "", t); cur = cur " " t } else { cur = $0 }; next }
		{ flush(); cur = $0 }
		END { if (in_sec) flush() }
		'
		;;
	diff)
		[ $# -eq 3 ] || usage
		[ -r "$2" ] && [ -r "$3" ] || { echo "kit-candidates: can't read $2 or $3" >&2; exit 2; }
		# The old file is read in BEGIN, so an empty one (or the same file twice) can't be
		# mistaken for the new one.
		awk -F '\t' -v OFS='\t' -v oldf="$2" '
		BEGIN {
			while ((getline line < oldf) > 0) {
				split(line, o, "\t")
				if (o[1] == "KC") { old_id[o[2]] = 1; old_kc[o[2] "\t" o[3] "\t" o[6]] = 1; old_open[o[2] "\t" o[6]] = (o[3] == "open") }
				else if (o[1] == "OLD") { old_line[o[4] "\t" o[5] "\t" o[6]] = 1; old_dated[o[4] "\t" o[5]] = 1 }
			}
			close(oldf)
		}
		$1 == "BAD" { print; next }
		$1 == "OLD" { if (!(($4 "\t" $5 "\t" $6) in old_line)) print "NEW", $2, $3, $4, $5, $6; next }
		$1 == "KC" {
			seen[$2]++
			if (!($2 in old_id)) {
				# A decided line that just got its ID (an older line with the same date and
				# target was there before) is a report being applied, not a new lesson.
				if ($3 == "open" || !(($4 "\t" $5) in old_dated)) print "NEW", $2, $3, $4, $5, $6
			} else if ($3 == "open") {
				if (!(($2 "\t" $6) in old_open) || !old_open[$2 "\t" $6]) print "CHANGED", $2, $3, $4, $5, $6
			} else if ($3 == "deferred" && !(($2 "\t" $3 "\t" $6) in old_kc)) {
				# A deferred line keeps its evidence, so a change is new evidence to weigh.
				print "CHANGED", $2, $3, $4, $5, $6
			}
		}
		END { for (id in seen) if (seen[id] > 1) print "DUP", id, "-", "-", "-", seen[id] " lines use this ID" }
		' "$3"
		;;
	*) usage ;;
esac
