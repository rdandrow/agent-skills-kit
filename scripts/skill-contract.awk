# Checks that plugin skills keep the profile contract. Called by scripts/check.sh as:
#   awk -f scripts/skill-contract.awk <template.md> <plugins/<plugin>/skills/<skill>/SKILL.md>... \
#       [<plugins/<plugin>/agents/<agent>.md>...]
# The first file is the profile template; the rest are plugin skills and agents, and the
# set of skills and agents that exist is taken from those paths. Agents get checks 1
# and 3. Prints one "✘ ..." line per problem and
# exits 1 if there were any.
#
# 1. Every profile reference resolves to the template: **Heading → Line** (when Heading
#    is a template heading), and profile's **Heading** / profile's **Line**, including
#    when "profile's" ends the previous line.
# 2. Every profile section a skill uses is named in its opening, the text before its
#    first "## " heading: as **Heading**, or as the left side of **Heading → Line**.
#    An agent reading only the opening then knows which sections to load. The
#    project-profile skill is exempt: it is the profile. The opening must also name
#    the `project-profile` skill (`kit-dev:project-profile` outside kit-dev): what to
#    do when the profile is missing or has a gap, instead of guessing.
# 3. Cross-plugin references use the namespaced name (`kit-ci:watch-pr-ci`,
#    `kit-agents:codebase-auditor`), and every namespaced name points at a skill or
#    agent that exists.
# Fenced code blocks (``` or ~~~, indented or not) are skipped.
#
# The template's heading and label rules ("## Heading", "- **Label:**") are read the
# same way by the shipped check-profile.sh (headings_and_labels, which
# sync-installs.sh calls) and harvest-cleanup.sh (structure()): change all three
# together, and check.sh's fixture check, which reads a fixture's profile its own way.

# `cur` is the skill being checked. finish_skill runs when the NEXT file starts, so
# FILENAME would already name the wrong file.
function fail(msg) { print "✘ " cur ": " msg; bad = 1 }

# plugins/<plugin>/skills/<skill>/SKILL.md or plugins/<plugin>/agents/<agent>.md, read
# from the end so ./ or absolute paths work.
function path_parts(path,   p, n) {
	n = split(path, p, "/")
	part_agent = (p[n] != "SKILL.md" && p[n - 1] == "agents")
	if (part_agent) { part_plugin = p[n - 2]; part_skill = p[n]; sub(/\.md$/, "", part_skill) }
	else { part_plugin = p[n - 3]; part_skill = p[n - 1] }
}

function finish_skill(   h) {
	# Agents are system prompts, not skills: they get checks 1 and 3, not the opening rule.
	if (cur == "" || cur_skill == "project-profile" || cur_agent) return
	for (h in needed)
		if (!(h in opening)) fail("uses profile section **" h "** but its opening doesn't name it")
	if (!names_fallback)
		fail("its opening doesn't say what to do when the profile is missing: name the `" (cur_plugin == "kit-dev" ? "" : "kit-dev:") "project-profile` skill there")
}

function profile_ref(span) {
	if (span in heading) needed[span] = 1
	else if (span in label_heading) needed[label_heading[span]] = 1
	else fail("profile's **" span "** isn't a heading or line in template.md")
}

BEGIN {
	arrow = " → "
	for (i = 2; i < ARGC; i++) {
		path_parts(ARGV[i])
		# Skills and agents share the namespace: `kit-agents:codebase-auditor` is valid,
		# and a bare agent name from another plugin is flagged like a bare skill name.
		plugin_of[part_skill] = part_plugin
		exists[part_plugin ":" part_skill] = 1
	}
}

# --- the template ---------------------------------------------------------------
FNR == NR {
	if ($0 ~ /^## /) { h = substr($0, 4); heading[h] = 1; next }
	if ($0 ~ /^- \*\*[^*]+:\*\*/) {
		l = $0; sub(/^- \*\*/, "", l); sub(/:\*\*.*/, "", l)
		if ((l in label_heading) && label_heading[l] != h) {
			print "✘ " FILENAME ": line **" l "** is under both **" label_heading[l] "** and **" h "**; profile's **" l "** would be ambiguous"
			bad = 1
		}
		pair[h arrow l] = 1; label_heading[l] = h
	}
	next
}

# --- each skill ------------------------------------------------------------------
FNR == 1 {
	finish_skill()
	cur = FILENAME
	path_parts(FILENAME); cur_plugin = part_plugin; cur_skill = part_skill; cur_agent = part_agent
	delete needed; delete opening; names_fallback = 0
	in_fm = 0; fm_done = 0; in_open = 1; in_code = 0; prev_tail = 0
}
!fm_done && /^---$/ { if (in_fm) fm_done = 1; in_fm = 1; next }
in_fm && !fm_done { next }
/^[ \t]*(```|~~~)/ { in_code = !in_code; next }
in_code { next }
/^## / { in_open = 0 }
{
	# Bold spans: profile references, and what the opening names.
	line = $0; first = 1
	while (match(line, /\*\*[^*]+\*\*/)) {
		span = substr(line, RSTART + 2, RLENGTH - 4)
		before = substr(line, 1, RSTART - 1)
		line = substr(line, RSTART + RLENGTH)
		after_profile = (before ~ /profile('|’)s $/) || (first && prev_tail && before ~ /^[ \t]*$/)
		first = 0
		h = index(span, arrow) ? substr(span, 1, index(span, arrow) - 1) : ""
		if (in_open) {
			opening[span] = 1
			if (h != "") opening[h] = 1
		}
		if (h != "" && ((h in heading) || after_profile)) {
			# **Settings → Branches** and other UI paths aren't profile references.
			if (!(span in pair)) fail("**" span "** isn't a line under that heading in template.md")
			else needed[h] = 1
		} else if (h == "" && after_profile) {
			profile_ref(span)
		}
	}
	prev_tail = ($0 ~ /profile('|’)s[ \t]*$/)
	if (in_open && $0 ~ /`(kit-dev:)?project-profile`/) names_fallback = 1
	# Backticked skill names.
	line = $0
	while (match(line, /`[a-z0-9:-]+`/)) {
		name = substr(line, RSTART + 1, RLENGTH - 2)
		line = substr(line, RSTART + RLENGTH)
		if (name ~ /^kit-[a-z0-9-]+:[a-z0-9-]+$/) {
			if (!(name in exists)) fail("`" name "` isn't a kit skill or agent")
		} else if ((name in plugin_of) && plugin_of[name] != cur_plugin) {
			fail("`" name "` is in another plugin; write `" plugin_of[name] ":" name "`")
		}
	}
}
END { finish_skill(); exit bad }
