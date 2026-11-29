# Checks that plugin skills keep the profile contract. Called by scripts/check.sh as:
#   awk -v skills="<plugin>:<skill> ..." -f scripts/skill-contract.awk <template.md> <SKILL.md>...
# The first file is the profile template; the rest are plugin skills at
# plugins/<plugin>/skills/<skill>/SKILL.md. Prints one "✘ ..." line per problem and
# exits 1 if there were any.
#
# 1. Every profile reference resolves to the template: **Heading → Line**, and
#    profile's **Heading** / profile's **Line**.
# 2. Every profile section a skill uses is named (in bold) in its opening, the text
#    before its first "## " heading, so an agent reading only the opening knows which
#    sections to load. The project-profile skill is exempt: it is the profile.
# 3. Cross-plugin references use the namespaced name (`kit-ci:watch-pr-ci`), and every
#    namespaced name points at a skill that exists.
# Fenced code blocks are skipped.

# `cur` is the skill being checked. finish_skill runs when the NEXT file starts, so
# FILENAME would already name the wrong file.
function fail(msg) { print "✘ " cur ": " msg; bad = 1 }

function finish_skill(   h) {
	if (cur == "" || cur_skill == "project-profile") return
	for (h in needed)
		if (!(h in opening)) fail("uses profile section **" h "** but its opening doesn't name it")
}

BEGIN {
	arrow = " → "
	n = split(skills, list, " ")
	for (i = 1; i <= n; i++) {
		split(list[i], ps, ":")
		plugin_of[ps[2]] = ps[1]
		exists[list[i]] = 1
	}
}

# --- the template ---------------------------------------------------------------
FNR == NR {
	if ($0 ~ /^## /) { h = substr($0, 4); heading[h] = 1; next }
	if ($0 ~ /^- \*\*[^*]+:\*\*/) {
		l = $0; sub(/^- \*\*/, "", l); sub(/:\*\*.*/, "", l)
		pair[h arrow l] = 1; label_heading[l] = h
	}
	next
}

# --- each skill ------------------------------------------------------------------
FNR == 1 {
	finish_skill()
	cur = FILENAME
	split(FILENAME, parts, "/")          # plugins/<plugin>/skills/<skill>/SKILL.md
	cur_plugin = parts[2]; cur_skill = parts[4]
	delete needed; delete opening
	in_fm = 0; fm_done = 0; in_open = 1; in_code = 0
}
!fm_done && /^---$/ { if (in_fm) fm_done = 1; in_fm = 1; next }
in_fm && !fm_done { next }
/^```/ { in_code = !in_code; next }
in_code { next }
/^## / { in_open = 0 }
{
	# Bold spans: profile references, and what the opening names.
	line = $0
	while (match(line, /\*\*[^*]+\*\*/)) {
		span = substr(line, RSTART + 2, RLENGTH - 4)
		before = substr(line, 1, RSTART - 1)
		line = substr(line, RSTART + RLENGTH)
		if (in_open) {
			# Naming a line counts as naming its section: **Test → E2E**, **Test locations**.
			opening[span] = 1
			if (index(span, arrow)) opening[substr(span, 1, index(span, arrow) - 1)] = 1
			if (span in label_heading) opening[label_heading[span]] = 1
		}
		if (index(span, arrow)) {
			h = substr(span, 1, index(span, arrow) - 1)
			if (!(span in pair)) fail("**" span "** isn't a line under that heading in template.md")
			else needed[h] = 1
		} else if (before ~ /profile's $/) {
			if (span in heading) needed[span] = 1
			else if (span in label_heading) needed[label_heading[span]] = 1
			else fail("profile's **" span "** isn't a heading or line in template.md")
		}
	}
	# Backticked skill names.
	line = $0
	while (match(line, /`[a-z0-9:-]+`/)) {
		name = substr(line, RSTART + 1, RLENGTH - 2)
		line = substr(line, RSTART + RLENGTH)
		if (name ~ /^kit-[a-z0-9-]+:[a-z0-9-]+$/) {
			if (!(name in exists)) fail("`" name "` isn't a kit skill")
		} else if ((name in plugin_of) && plugin_of[name] != cur_plugin) {
			fail("`" name "` is in another plugin; write `" plugin_of[name] ":" name "`")
		}
	}
}
END { finish_skill(); exit bad }
