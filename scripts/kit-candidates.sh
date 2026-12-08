#!/usr/bin/env bash
# Read a repo's Kit candidates: its .claude/kit-candidates.md (the format is in the
# comment at the top of plugins/kit-dev/skills/project-profile/kit-candidates-template.md),
# or the "## Kit candidates" section of a profile that still has one (where they lived
# before they got their own file).
#
#   kit-candidates.sh parse --file < kit-candidates.md  # one TAB-separated row per line
#   kit-candidates.sh parse < profile.md                # the same, from the old section
#   kit-candidates.sh parse [--file] --lines < …        # plus each entry's first and
#                                                       # last line number in the file
#   kit-candidates.sh diff <old.tsv> <new.tsv>          # what a harvest should look at
#
# With --file the whole input is candidates: its "# " title (the first such line) is
# skipped, and any other heading is a malformed line (nothing in the file is silently
# left out). Without it, only the lines under "## Kit candidates" are read, up to the
# next "## " heading. A CR at the end of a line (a file saved with CRLF) is dropped.
#
# parse prints, for each line read (outside a <!-- --> comment):
#   KC   <TAB> <id> <TAB> <status> <TAB> <date> <TAB> <target> <TAB> <lesson>
#   OLD  <TAB> -    <TAB> -        <TAB> <date> <TAB> <target> <TAB> <lesson>   (no ID yet)
#   BAD  <TAB> -    <TAB> -        <TAB> -      <TAB> -        <TAB> <the line as written>
# <target> is everything in the parentheses, up to the first "): ": a kit skill
# (kit-dev:run-locally), "new: <plugin>:<name>" for a skill the kit doesn't have, or
# whatever an older line says (they name targets loosely). It isn't checked.
# A line that starts with spaces continues the one above it, and so does an indented
# paragraph after a blank line (a second paragraph of the same entry: read as a stray
# line, it was stranded when the entry moved or shrank). "none yet" and blank lines
# are skipped. A KC line whose status isn't one of open, covered kit#<n>,
# deferred, or declined is BAD. TABs inside a line become spaces.
#
# diff compares two parse outputs (an earlier version, then the newest; for a repo
# with candidates in both places, the rows of both, one after the other)
# and prints, for a harvest to read:
#   NEW      a KC or older-format line that wasn't there before
#   CHANGED  an open KC line whose lesson changed, or that went back to open; or a
#            deferred line whose lesson changed (deferred lines keep their evidence,
#            so a change is new evidence)
#   CHANGED  also an open line whose target alone changed (same ID, date, and lesson:
#            "new" became "new: <plugin>:<name>"); on a decided line that's not reported
#   DUP      an ID used by more than one line, or an ID the old version gave a line
#            with another date, or another target and lesson (both: two branches added
#            one at once)
#   BAD      every malformed line, whether or not it's new
# Not reported, because they're a harvest's report being applied: a covered or
# declined line whose text changed (it shrank), a line whose status moved from open to
# a decided one, a line that got an ID (or a new one) with its text unchanged, and a
# decided line that just got its ID (or, renumbered as a duplicate, a new one) in place
# of an earlier line with the same date and target. Each output
# row is TAB-separated: <kind> <id or "-"> <status> <date> <target> <lesson>.
#
# Exit: 0 (rows may or may not be printed), 2 bad usage or unreadable input.
set -uo pipefail

usage() { echo "usage: kit-candidates.sh parse [--file] [--lines] < kit-candidates.md or profile.md | diff <old.tsv> <new.tsv>" >&2; exit 2; }

case "${1:-}" in
	parse)
		lines=0 whole=0
		shift
		for arg in "$@"; do
			case "$arg" in
				--lines) lines=1 ;;
				--file) whole=1 ;;
				*) usage ;;
			esac
		done
		awk -v lines="$lines" -v whole="$whole" '
		BEGIN { in_sec = whole }
		# With lines=1, every row ends with two more columns: the first and last
		# line of the entry in the file (an entry can wrap onto indented lines).
		function out(row) { if (lines) row = row "\t" first "\t" last; print row }
		# The target runs to the first "): ", so it may itself hold parentheses.
		function target_of(x,   i) { i = index(x, "): "); return i ? substr(x, 1, i - 1) : x }
		function flush() {
			if (cur == "") return
			gsub(/\t/, " ", cur)
			if (match(cur, /^- KC-[0-9]+ \[[^]]*\] [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] \(.*\): /)) {
				rest = cur; sub(/^- KC-/, "", rest)
				id = rest; sub(/ .*/, "", id)
				st = rest; sub(/^[0-9]+ \[/, "", st); sub(/\].*/, "", st)
				dt = rest; sub(/^[^]]*\] /, "", dt); dt = substr(dt, 1, 10)
				tg = rest; sub(/^[^]]*\] [0-9-]+ \(/, "", tg); tg = target_of(tg)
				ls = rest; sub(/^[^]]*\] [0-9-]+ \(/, "", ls); ls = substr(ls, length(tg) + 4)
				if (st ~ /^(open|deferred|declined|covered kit#[0-9]+)$/)
					out(sprintf("KC\tKC-%s\t%s\t%s\t%s\t%s", id, st, dt, tg, ls))
				else
					out(sprintf("BAD\t-\t-\t-\t-\t%s", cur))
			} else if (match(cur, /^- [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] \(.*\): /)) {
				dt = substr(cur, 3, 10)
				tg = cur; sub(/^- [0-9-]+ \(/, "", tg); tg = target_of(tg)
				ls = cur; sub(/^- [0-9-]+ \(/, "", ls); ls = substr(ls, length(tg) + 4)
				out(sprintf("OLD\t-\t-\t%s\t%s\t%s", dt, tg, ls))
			} else {
				out(sprintf("BAD\t-\t-\t-\t-\t%s", cur))
			}
			cur = ""
		}
		{ sub(/\r$/, "") }
		in_sec && in_com { if ($0 ~ /-->/) in_com = 0; next }
		# The whole file: its title (the first "# " line) is no candidate; any other
		# heading falls through to the last rule and comes out BAD.
		whole && /^# / && !titled { titled = 1; flush(); next }
		!whole && /^## / { if (in_sec) { flush(); in_sec = 0 } }
		!whole && /^## Kit candidates[ \t]*$/ { in_sec = 1; in_com = 0; next }
		!in_sec { next }
		/^[ \t]*<!--/ { flush(); if ($0 !~ /-->/) in_com = 1; next }
		# A blank line does not end the entry: an indented line after it that is not
		# a new candidate goes on with it (the rule below), and every other kind of
		# line ends the entry itself.
		/^[ \t]*$/ { next }
		/^[ \t]*none yet[ \t.]*$/ { flush(); next }
		# A bullet that starts a candidate (even indented, or with "*") is a new entry;
		# any other indented line continues the one above.
		/^[ \t]*[-*] (KC-[0-9]|[0-9][0-9][0-9][0-9]-)/ { flush(); cur = $0; sub(/^[ \t]*[-*] /, "- ", cur); first = last = NR; next }
		/^[ \t]+/ { if (cur != "") { t = $0; sub(/^[ \t]+/, "", t); cur = cur " " t; last = NR } else { cur = $0; first = last = NR }; next }
		{ flush(); cur = $0; first = last = NR }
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
				# The IDs that had each date and target. A decided line that turns up with a
				# new ID is one of them renumbered only if that ID no longer has them.
				if (o[1] == "KC") old_by[o[4] "\t" o[5]] = old_by[o[4] "\t" o[5]] o[2] " "
				if (o[1] == "KC") { old_idd[o[2] "\t" o[4]] = 1; old_id[o[2]] = 1; old_ls[o[2] "\t" o[6]] = 1; old_open[o[2] "\t" o[6]] = (o[3] == "open"); old_dt[o[2] "\t" o[4] "\t" o[5]] = 1 }
				else if (o[1] == "OLD") { old_line[o[4] "\t" o[5] "\t" o[6]] = 1; old_dated[o[4] "\t" o[5]] = 1 }
				# The same lesson under any ID or none: a line that only got a (new) ID.
				if (o[1] == "KC" || o[1] == "OLD") old_text[o[4] "\t" o[5] "\t" o[6]] = 1
			}
			close(oldf)
		}
		$1 == "BAD" { print; next }
		$1 == "OLD" { if (!(($4 "\t" $5 "\t" $6) in old_line)) print "NEW", $2, $3, $4, $5, $6; next }
		$1 == "KC" {
			seen[$2]++
			new_dt[$2 "\t" $4 "\t" $5] = 1
			if (!($2 in old_id)) {
				# A report being applied, not a new lesson: the same text that was there
				# before under no ID (an older line) or another one (a renumbered duplicate),
				# or a decided line that got its ID and shrank (same date and target).
				if (($4 "\t" $5 "\t" $6) in old_text) next
				if ($3 == "open") print "NEW", $2, $3, $4, $5, $6
				else if (($4 "\t" $5) in old_dated) next
				else if (($4 "\t" $5) in old_by) { held[++nheld] = $0 }   # decided in END
				else print "NEW", $2, $3, $4, $5, $6
			} else if (!(($2 "\t" $4 "\t" $5) in old_dt)) {
				if ((($2 "\t" $4) in old_idd) && (($2 "\t" $6) in old_ls)) {
					# The same line (ID, date, lesson) with a new target: retargeted, which
					# is worth a read while the line is open.
					if ($3 == "open") print "CHANGED", $2, $3, $4, $5, $6
					next
				}
				# Same ID, but a different date, or target and lesson: another line reused
				# the number.
				print "DUP", $2, $3, $4, $5, "reuses an ID an earlier line had: " $6
			} else if ($3 == "open") {
				if (!(($2 "\t" $6) in old_open) || !old_open[$2 "\t" $6]) print "CHANGED", $2, $3, $4, $5, $6
			} else if ($3 == "deferred" && !(($2 "\t" $6) in old_ls)) {
				# A deferred line keeps its evidence, so a new lesson text is new evidence
				# (moving an open line to deferred with the same text is not).
				print "CHANGED", $2, $3, $4, $5, $6
			}
		}
		END {
			for (n = 1; n <= nheld; n++) {
				split(held[n], h, "\t"); gone = 0
				m = split(old_by[h[4] "\t" h[5]], ids, " ")
				for (q = 1; q <= m; q++) if (!((ids[q] "\t" h[4] "\t" h[5]) in new_dt)) gone = 1
				if (!gone) print "NEW", h[2], h[3], h[4], h[5], h[6]
			}
			for (id in seen) if (seen[id] > 1) print "DUP", id, "-", "-", "-", seen[id] " lines use this ID"
		}
		' "$3"
		;;
	*) usage ;;
esac
