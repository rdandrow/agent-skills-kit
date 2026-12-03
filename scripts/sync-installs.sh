#!/usr/bin/env bash
# Bring every source repo's kit plugin installs up to date after a release, and report
# each repo's profile drift from the template.
#
#   scripts/sync-installs.sh             # refresh the catalog, update or install, report
#   scripts/sync-installs.sh --dry-run   # refresh the catalog and report what it would do
#
# Sources come from the gitignored .harvest-sources file (the harvest's list; see
# scripts/harvest-scan.sh). For each repo:
#   1. check-installs.sh (kit-dev's, reused) lists each enabled kit plugin's status
#      against the catalog, refreshed once at the start.
#   2. Each BEHIND plugin gets `claude plugin update <p>@agent-skills-kit --scope <s>`,
#      each MISSING one `claude plugin install … --scope project`, run from the repo's
#      root. No -y: a marketplace-declared command needs a person, so it fails here.
#   3. .claude/settings.json and settings.local.json are backed up first. Afterwards a
#      file whose parsed content is unchanged gets its original bytes back (the CLI can
#      reorder keys). One whose content changed is left as the CLI wrote it and
#      reported, with the original kept for comparison.
#   4. check-installs.sh runs again, and its statuses are the result.
# It also reports plugins the repo's default branch enables but the checked-out branch
# doesn't ("enabled on the base branch only": not installed from here), and the
# profile's headings and line labels, on the default branch, that template.md has and
# the profile lacks, or the other way round.
#
# It never commits, pushes, switches branches, or touches files other than the two
# settings files (which end byte-identical unless the CLI changed their content).
# Run it under bash (zsh doesn't split words the way this script expects).
#
# Files can be moved for tests: HARVEST_SOURCES; Claude Code's own CLAUDE_CONFIG_DIR.
# Exit: 0 every plugin ok after the run; 1 a plugin isn't ok, an update or install
# failed, or a settings file's content changed; 2 the run couldn't start (no sources,
# a missing tool, the catalog refresh failed).
set -uo pipefail

dry=0
for arg in "$@"; do
	case "$arg" in
		--dry-run) dry=1 ;;
		*) echo "usage: sync-installs.sh [--dry-run]" >&2; exit 2 ;;
	esac
done

kit=$(cd "$(dirname "$0")/.." && pwd)
check=$kit/plugins/kit-dev/skills/project-profile/check-installs.sh
template=$kit/plugins/kit-dev/skills/project-profile/template.md
sources=${HARVEST_SOURCES:-$kit/.harvest-sources}
market=agent-skills-kit
for tool in git jq python3 claude; do
	command -v "$tool" >/dev/null || { echo "✘ sync-installs: needs $tool" >&2; exit 2; }
done
[ -f "$sources" ] || { echo "✘ sync-installs: no $sources (see .claude/skills/harvest/SKILL.md)" >&2; exit 2; }

work=$(mktemp -d "${TMPDIR:-/tmp}/kit-sync.XXXXXX") || exit 2
echo "Backups and logs: $work"
echo "Refreshing the $market catalog…"
claude plugin marketplace update "$market" >"$work/refresh.log" 2>&1 \
	|| { cat "$work/refresh.log" >&2; echo "✘ sync-installs: the catalog refresh failed; nothing was changed" >&2; exit 2; }

# headings_and_labels <profile>: "Heading" and "Heading → Label" lines, sorted.
headings_and_labels() {
	awk '
	/^## / { h = substr($0, 4); sub(/[ \t]+$/, "", h); print h; next }
	h != "" && /^- \*\*[^*]+:\*\*/ { l = $0; sub(/^- \*\*/, "", l); sub(/:\*\*.*/, "", l); print h " → " l }
	' "$1" | sort -u
}
headings_and_labels "$template" >"$work/template.txt"

default_branch() { # <repo>
	local d
	d=$(git -C "$1" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
	if [ -n "$d" ] && git -C "$1" rev-parse -q --verify "$d" >/dev/null; then echo "$d"; return; fi
	for d in origin/main origin/master main master; do
		if git -C "$1" rev-parse -q --verify "$d" >/dev/null; then echo "$d"; return; fi
	done
}
# enabled_kit <settings json on stdin>: the kit plugins it enables, one per line.
enabled_kit() { jq -r --arg m "@$market" '(.enabledPlugins // {}) | to_entries[] | select(.value == true and (.key | endswith($m))) | .key | sub("@.*"; "")' 2>/dev/null | sort -u; }

status=0
summary=()
while read -r src _; do
	case "$src" in '' | '#'*) continue ;; esac
	src=${src/#\~/$HOME}
	name=$(basename "$src")
	echo
	echo "################ $name ($src)"
	root=$(git -C "$src" rev-parse --show-toplevel 2>/dev/null) || { echo "  ✘ not a git repo"; summary+=("$name: not a git repo"); status=1; continue; }
	id=$(printf '%s' "$root" | sed 's#^/##; s#[^A-Za-z0-9._-]#_#g')
	mkdir -p "$work/$id"
	default=$(default_branch "$root")
	echo "  on branch: $(git -C "$root" branch --show-current)   default: ${default:-unknown}"

	# --offline: the catalog was refreshed once above, so "ok (cache)" here is current.
	(cd "$root" && "$check" --offline --tsv) 2>"$work/$id/before.err" | sed $'s/\tok (cache)\t/\tok\t/' >"$work/$id/before.tsv"
	rc=${PIPESTATUS[0]}
	if [ "$rc" -eq 2 ]; then
		echo "  ✘ check-installs couldn't run:"; sed 's/^/      /' "$work/$id/before.err"
		summary+=("$name: check-installs couldn't run"); status=1; continue
	fi

	# Plugins the default branch enables that this checkout doesn't.
	if [ -n "$default" ] && [ "$default" != "$(git -C "$root" branch --show-current)" ]; then
		base_only=$(comm -23 \
			<(git -C "$root" show "$default:.claude/settings.json" 2>/dev/null | enabled_kit) \
			<(cat "$root/.claude/settings.json" 2>/dev/null | enabled_kit))
		for p in $base_only; do echo "  ⚠ $p: enabled on the base branch only (not installed from this checkout)"; done
	fi

	# Back up the settings files the CLI may rewrite.
	for f in settings.json settings.local.json; do
		if [ -f "$root/.claude/$f" ]; then cp -p "$root/.claude/$f" "$work/$id/$f"; else : >"$work/$id/$f.absent"; fi
	done

	acted=0
	while IFS=$'\t' read -r plugin have latest before action; do
		[ -n "$plugin" ] || continue
		case "$action" in
			"update "*) cmd=(plugin update "$plugin@$market" --scope "${action#update }") ;;
			install) cmd=(plugin install "$plugin@$market" --scope project) ;;
			*) continue ;;
		esac
		acted=1
		if [ $dry -eq 1 ]; then
			echo "  would run: claude ${cmd[*]}   ($plugin $have → $latest, $before)"
			continue
		fi
		echo "  running: claude ${cmd[*]}"
		if ! (cd "$root" && claude "${cmd[@]}") >"$work/$id/$plugin.log" 2>&1; then
			echo "  ✘ $plugin: the command failed:"; sed 's/^/      /' "$work/$id/$plugin.log"
			status=1
		fi
	done <"$work/$id/before.tsv"

	# Settings files: same bytes, or the same content in a new order (restored), or
	# changed (left as written, reported).
	for f in settings.json settings.local.json; do
		cur=$root/.claude/$f
		if [ -f "$work/$id/$f.absent" ]; then
			[ ! -e "$cur" ] || { echo "  ⚠ .claude/$f: created by the CLI; review it"; status=1; }
			continue
		fi
		if [ ! -e "$cur" ]; then
			cp -p "$work/$id/$f" "$cur"; echo "  ⚠ .claude/$f: removed by the CLI; restored"; status=1
		elif cmp -s "$work/$id/$f" "$cur"; then
			:
		elif [ "$(jq -S . "$work/$id/$f" 2>/dev/null)" = "$(jq -S . "$cur" 2>/dev/null)" ] && [ -n "$(jq -S . "$cur" 2>/dev/null)" ]; then
			cp -p "$work/$id/$f" "$cur"; echo "  ✔ .claude/$f: reordered by the CLI; original bytes restored"
		else
			echo "  ⚠ .claude/$f: content changed by the CLI; left as written. Original: $work/$id/$f"
			status=1
		fi
	done

	if [ $acted -eq 1 ] && [ $dry -eq 0 ]; then
		(cd "$root" && "$check" --offline --tsv) 2>"$work/$id/after.err" | sed $'s/\tok (cache)\t/\tok\t/' >"$work/$id/after.tsv"
	else
		cp "$work/$id/before.tsv" "$work/$id/after.tsv"
	fi
	printf '  %-14s %-10s %-10s %-12s %s\n' plugin installed catalog before after
	join -t $'\t' -a 1 <(sort "$work/$id/before.tsv") <(sort "$work/$id/after.tsv") \
		| awk -F '\t' -v dry=$dry '{
			# before.tsv: plugin installed catalog status action; after.tsv adds the same.
			printf "  %-14s %-10s %-10s %-12s %s\n", $1, (dry == 1 ? $2 : $6), $3, $4, (dry == 1 ? "(dry run)" : $8 " (was " $2 ")")
		}'
	if [ $dry -eq 0 ] && grep -qv $'\tok\t' "$work/$id/after.tsv"; then
		status=1; summary+=("$name: not every plugin is ok")
	fi

	# Profile drift, on the default branch.
	if [ -n "$default" ] && git -C "$root" cat-file -e "$default:.claude/project-profile.md" 2>/dev/null; then
		git -C "$root" show "$default:.claude/project-profile.md" >"$work/$id/profile.md"
		headings_and_labels "$work/$id/profile.md" >"$work/$id/profile.txt"
		missing=$(comm -23 "$work/template.txt" "$work/$id/profile.txt")
		extra=$(comm -13 "$work/template.txt" "$work/$id/profile.txt")
		if [ -z "$missing$extra" ]; then
			echo "  profile ($default): matches the template"
		else
			echo "  profile ($default):"
			[ -z "$missing" ] || printf '%s\n' "$missing" | sed 's/^/      missing: /'
			[ -z "$extra" ] || printf '%s\n' "$extra" | sed 's/^/      extra:   /'
		fi
	else
		echo "  profile: none on ${default:-the default branch}"
	fi
done <"$sources"

echo
if [ ${#summary[@]} -gt 0 ]; then printf '✘ %s\n' "${summary[@]}"; fi
if [ $dry -eq 1 ]; then echo "(dry run: nothing was installed or changed)"; fi
[ $status -eq 0 ] && [ $dry -eq 0 ] && echo "✔ every source repo's kit plugins are up to date"
exit $status
