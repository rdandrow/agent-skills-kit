#!/usr/bin/env bash
# Bring every source repo's kit plugin installs up to date after a release, and report
# each repo's profile drift from the template.
#
#   scripts/sync-installs.sh             # refresh the catalog, update or install, report
#   scripts/sync-installs.sh --dry-run   # refresh the catalog and report what it would do
#                                        # (it changes no repo and installs nothing; the
#                                        # cached catalog and remote-tracking refs update)
#
# Sources come from the gitignored .harvest-sources file (the harvest's list; see
# scripts/harvest-scan.sh). For each repo:
#   1. check-installs.sh (kit-dev's, reused) lists each enabled kit plugin's status
#      against the catalog, refreshed once at the start.
#   2. Each BEHIND plugin installed for the project gets `claude plugin update
#      <p>@agent-skills-kit --scope project`, each MISSING one `claude plugin install …
#      --scope project`, run from the repo's root (installs are recorded per path, so
#      this is the checkout's own install, on whatever branch it's on). No -y: a
#      marketplace-declared command needs a person, so it fails here. A plugin
#      installed for you at user scope isn't updated from every repo: it's reported
#      once, with its command, for you to run.
#   3. .claude/settings.json and settings.local.json are backed up first and always
#      restored to their original bytes afterwards (the install lives in Claude Code's
#      own files, not these). If the CLI changed their content, not just their order,
#      its version is saved next to the backup and reported: a branch someone is
#      working on keeps exactly what it had.
#   4. check-installs.sh runs again, and its statuses are the result.
# It also reports plugins the repo's default branch enables but the checked-out branch
# doesn't ("enabled on the base branch only": not installed from here), and the
# profile's headings and line labels, on the default branch, that template.md has and
# the profile lacks, or the other way round. Kit candidates have their own file
# (.claude/kit-candidates.md): a profile that still has the section is reported as
# one to move, and a candidates file whose format comment isn't the one in
# kit-candidates-template.md is reported too (harvest-cleanup.sh's patch does both).
#
# It never commits, pushes, switches branches, or touches files other than the two
# settings files (which end byte-identical unless the CLI changed their content). It
# fetches each repo, as harvest-scan.sh does, so the default branch is read as it is now.
# Run it under bash (zsh doesn't split words the way this script expects).
#
# It refuses to run (but --dry-run still reports) when the agent-skills-kit marketplace
# is registered from a local directory instead of GitHub: that would install a working
# tree into every repo (CLAUDE.md, "Developing against a real repo").
#
# Files can be moved for tests: HARVEST_SOURCES; Claude Code's own CLAUDE_CONFIG_DIR.
# Exit: 0 every plugin ok after the run; 1 a plugin isn't ok, an update or install
# failed, a user-scope plugin needs your update, or the CLI changed a settings file's
# content (restored, and reported); 2 the run couldn't start (no sources, a missing
# tool, a local marketplace, the catalog refresh failed).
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
cand_template=$kit/plugins/kit-dev/skills/project-profile/kit-candidates-template.md
sources=${HARVEST_SOURCES:-$kit/.harvest-sources}
market=agent-skills-kit
for tool in git jq python3 claude; do
	command -v "$tool" >/dev/null || { echo "✘ sync-installs: needs $tool" >&2; exit 2; }
done
[ -f "$sources" ] || { echo "✘ sync-installs: no $sources (see .claude/skills/harvest/SKILL.md)" >&2; exit 2; }
[ -f "$cand_template" ] || { echo "✘ sync-installs: no $cand_template" >&2; exit 2; }

# Where the catalog comes from: GitHub, or a local checkout registered under the
# kit's name while developing against a real repo.
known=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/known_marketplaces.json
source_kind=$(jq -r --arg m "$market" '.[$m].source.source // "unknown"' "$known" 2>/dev/null || echo unknown)
if [ "$source_kind" != github ]; then
	echo "⚠ the $market marketplace is registered from '$source_kind', not GitHub (a local checkout?)." >&2
	if [ $dry -eq 0 ]; then
		echo "✘ sync-installs: refusing to install it into every source repo. Remove it and add rdandrow/$market again (CLAUDE.md, \"Developing against a real repo\"), or use --dry-run." >&2
		exit 2
	fi
fi

# Kept on purpose (no cleanup trap): it holds the settings backups and the CLI's logs.
work=$(mktemp -d "${TMPDIR:-/tmp}/kit-sync.XXXXXX") || exit 2
echo "Backups and logs: $work"
echo "Refreshing the $market catalog…"
claude plugin marketplace update "$market" >"$work/refresh.log" 2>&1 \
	|| { cat "$work/refresh.log" >&2; echo "✘ sync-installs: the catalog refresh failed; nothing was changed" >&2; exit 2; }

# headings_and_labels <profile>: "Heading" and "Heading → Label" lines, sorted. The
# same heading and label rules as scripts/skill-contract.awk (which defines the profile
# contract) and harvest-cleanup.sh's structure(); change all three together. Comment blocks (lines starting with <!--) are
# skipped; a label's inline <!-- hint --> is not.
headings_and_labels() {
	awk '
	/^[ \t]*<!--/ { if ($0 !~ /-->/) in_com = 1; next }   # a comment block, not an inline hint
	in_com { if ($0 ~ /-->/) in_com = 0; next }
	/^## / { h = substr($0, 4); sub(/[ \t]+$/, "", h); print h; next }
	h != "" && /^- \*\*[^*]+:\*\*/ { l = $0; sub(/^- \*\*/, "", l); sub(/:\*\*.*/, "", l); print h " → " l }
	' "$1" | sort -u
}
headings_and_labels "$template" >"$work/template.txt"
# first_comment <file>: its first comment block (in a candidates file, the format).
first_comment() { awk '/^[ \t]*<!--/ { c = 1 } c { print } c && /-->/ { exit }' "$1"; }

# state_id, default_branch, PROFILE_PATH, CANDIDATES_PATH: shared with harvest-scan.sh.
# shellcheck source=scripts/lib/repo.sh
. "$kit/scripts/lib/repo.sh"
# enabled_kit <settings json on stdin>: the kit plugins it enables, one per line.
enabled_kit() { jq -r --arg m "@$market" '(.enabledPlugins // {}) | to_entries[] | select(.value and (.key | endswith($m))) | .key | sub("@.*"; "")' 2>/dev/null | sort -u; }

status=0
summary=()
user_scope=" "   # plugins installed at user scope that need an update, reported once
while read -r src _; do
	case "$src" in '' | '#'*) continue ;; esac
	src=${src/#\~/$HOME}
	name=$(basename "$src")
	echo
	echo "################ $name ($src)"
	root=$(git -C "$src" rev-parse --show-toplevel 2>/dev/null) || { echo "  ✘ not a git repo"; summary+=("$name: not a git repo"); status=1; continue; }
	id=$(state_id "$root")
	mkdir -p "$work/$id"
	# Read the default branch as it is now on the remote, as harvest-scan.sh does (no
	# pruning; only remote-tracking refs change).
	git -C "$root" fetch -q --all 2>/dev/null || echo "  ⚠ fetch failed; using local refs"
	default=$(default_branch "$root")
	echo "  on branch: $(git -C "$root" branch --show-current)   default: ${default:-unknown}"

	# --offline: the catalog was refreshed once above. Exit 0 or 1 (something to do)
	# with rows is an answer; anything else, or no rows with an error, is a failure.
	(cd "$root" && "$check" --offline --tsv) >"$work/$id/before.tsv" 2>"$work/$id/before.err"
	rc=$?
	if [ "$rc" -gt 1 ] || { [ "$rc" -ne 0 ] && [ ! -s "$work/$id/before.tsv" ]; }; then
		echo "  ✘ check-installs couldn't run:"; sed 's/^/      /' "$work/$id/before.err"
		summary+=("$name: check-installs couldn't run"); status=1; continue
	fi

	# Plugins the default branch enables that this checkout doesn't.
	# Compared with what check-installs found enabled here (user, project, and local
	# settings together), so a plugin enabled in settings.local.json isn't flagged.
	if [ -n "$default" ] && [ "${default#origin/}" != "$(git -C "$root" branch --show-current)" ]; then
		base_only=$(comm -23 \
			<(git -C "$root" show "$default:.claude/settings.json" 2>/dev/null | enabled_kit) \
			<(cut -f1 "$work/$id/before.tsv" | sort -u))
		for p in $base_only; do echo "  ⚠ $p: enabled on the base branch only (not installed from this checkout)"; done
	fi

	# Back up the settings files the CLI may rewrite.
	for f in settings.json settings.local.json; do
		if [ -f "$root/.claude/$f" ]; then cp -p "$root/.claude/$f" "$work/$id/$f"; else : >"$work/$id/$f.absent"; fi
	done

	acted=0
	while IFS=$'\t' read -r plugin have latest before action _; do
		[ -n "$plugin" ] || continue
		case "$action" in
			"update user")
				case "$user_scope" in *" $plugin "*) ;; *) user_scope="$user_scope$plugin " ;; esac
				continue ;;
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
		# </dev/null: the loop reads its rows from stdin, and a prompt must fail, not eat them.
		if ! (cd "$root" && claude "${cmd[@]}") </dev/null >"$work/$id/$plugin.log" 2>&1; then
			echo "  ✘ $plugin: the command failed:"; sed 's/^/      /' "$work/$id/$plugin.log"
			status=1
		fi
	done <"$work/$id/before.tsv"

	# Settings files: always back to their original bytes. A content change the CLI
	# made (not just a new key order) is saved and reported, not kept.
	for f in settings.json settings.local.json; do
		cur=$root/.claude/$f
		if [ -f "$work/$id/$f.absent" ]; then
			if [ -e "$cur" ]; then
				mv "$cur" "$work/$id/$f.from-cli"
				echo "  ⚠ .claude/$f: created by the CLI; removed again (its version: $work/$id/$f.from-cli)"; status=1
			fi
			continue
		fi
		if [ ! -e "$cur" ]; then
			cp -p "$work/$id/$f" "$cur"; echo "  ⚠ .claude/$f: removed by the CLI; restored"; status=1
		elif ! cmp -s "$work/$id/$f" "$cur"; then
			cp -p "$cur" "$work/$id/$f.from-cli"
			cp -p "$work/$id/$f" "$cur"
			if [ -n "$(jq -S . "$cur" 2>/dev/null)" ] && [ "$(jq -S . "$work/$id/$f" 2>/dev/null)" = "$(jq -S . "$work/$id/$f.from-cli" 2>/dev/null)" ]; then
				echo "  ✔ .claude/$f: reordered by the CLI; original bytes restored"
			else
				echo "  ⚠ .claude/$f: the CLI changed its content; original restored. The CLI's version: $work/$id/$f.from-cli"
				status=1
			fi
		fi
	done

	if [ $acted -eq 1 ] && [ $dry -eq 0 ]; then
		(cd "$root" && "$check" --offline --tsv) >"$work/$id/after.tsv" 2>"$work/$id/after.err"
		rc=$?
		if [ "$rc" -gt 1 ] || [ ! -s "$work/$id/after.tsv" ]; then
			echo "  ✘ check-installs couldn't run after the changes (exit $rc):"; sed 's/^/      /' "$work/$id/after.err"
			summary+=("$name: couldn't check the result"); status=1; continue
		fi
	else
		cp "$work/$id/before.tsv" "$work/$id/after.tsv"
	fi
	printf '  %-14s %-10s %-10s %-12s %s\n' plugin installed catalog before after
	join -t $'\t' -a 1 <(cut -f1-5 "$work/$id/before.tsv" | sort) <(cut -f1-5 "$work/$id/after.tsv" | sort) \
		| awk -F '\t' -v dry=$dry '{
			# before.tsv: plugin installed catalog status action; after.tsv adds the same.
			printf "  %-14s %-10s %-10s %-12s %s\n", $1, (dry == 1 ? $2 : $6), $3, $4, (dry == 1 ? "(dry run)" : $8 " (was " $2 ")")
		}'
	if [ $dry -eq 0 ] && grep -qv $'\tok\t' "$work/$id/after.tsv"; then
		status=1; summary+=("$name: not every plugin is ok")
	fi

	# Profile drift, on the default branch.
	if [ -n "$default" ] && git -C "$root" cat-file -e "$default:$PROFILE_PATH" 2>/dev/null; then
		git -C "$root" show "$default:$PROFILE_PATH" >"$work/$id/profile.md"
		headings_and_labels "$work/$id/profile.md" >"$work/$id/profile.txt"
		missing=$(comm -23 "$work/template.txt" "$work/$id/profile.txt")
		extra=$(comm -13 "$work/template.txt" "$work/$id/profile.txt")
		# Kit candidates left the profile for their own file. A profile that still has
		# the section isn't carrying an extra heading: it has a move to make.
		move=""
		if grep -q '^## Kit candidates[[:space:]]*$' "$work/$id/profile.md"; then
			extra=$(printf '%s\n' "$extra" | grep -v '^Kit candidates\( → .*\)\{0,1\}$' || true)
			move="the Kit candidates section, to $CANDIDATES_PATH (scripts/harvest-cleanup.sh writes the patch)"
		fi
		# The candidates file's comment defines the line format (harvest-cleanup.sh
		# replaces one that differs, or adds a missing one, the same way).
		comment=""
		if git -C "$root" cat-file -e "$default:$CANDIDATES_PATH" 2>/dev/null; then
			git -C "$root" show "$default:$CANDIDATES_PATH" >"$work/$id/candidates.md"
			if [ "$(first_comment "$work/$id/candidates.md")" != "$(first_comment "$cand_template")" ]; then
				comment="$CANDIDATES_PATH: its format comment isn't the template's (scripts/harvest-cleanup.sh writes the patch)"
			fi
		fi
		if [ -z "$missing$extra$move$comment" ]; then
			echo "  profile ($default): matches the template"
		else
			echo "  profile ($default):"
			[ -z "$missing" ] || printf '%s\n' "$missing" | sed 's/^/      missing: /'
			[ -z "$extra" ] || printf '%s\n' "$extra" | sed 's/^/      extra:   /'
			[ -z "$move" ] || echo "      move:    $move"
			[ -z "$comment" ] || echo "      $comment"
		fi
	else
		echo "  profile: none on ${default:-the default branch}"
	fi
done <"$sources"

echo
for p in $user_scope; do
	echo "⚠ $p is installed for you at user scope and is behind. Update it once yourself: claude plugin update $p@$market --scope user"
	status=1
done
if [ ${#summary[@]} -gt 0 ]; then printf '✘ %s\n' "${summary[@]}"; fi
if [ $dry -eq 1 ]; then echo "(dry run: nothing was installed, and no repo was changed; the cached catalog was refreshed)"; fi
[ $status -eq 0 ] && [ $dry -eq 0 ] && echo "✔ every source repo's kit plugins are up to date"
exit $status
