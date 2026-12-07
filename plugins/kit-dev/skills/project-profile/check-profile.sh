#!/usr/bin/env bash
# Compare a repo's .claude/project-profile.md with the profile template next to this
# script, and say which headings and lines the profile lacks. Every kit skill reads the
# profile by heading and label, so a line the template gained since the profile was
# written is found here, in one run, instead of when a skill stops to ask for it.
#
# Usage (from anywhere inside the repo, including a subdirectory):
#   check-profile.sh                # this repo's .claude/project-profile.md
#   check-profile.sh <profile>      # that file; its Kit candidates file is the
#                                   # kit-candidates.md next to it
#   check-profile.sh --list <file>  # that file's headings and "Heading → Label" lines,
#                                   # sorted, one per line, and nothing else (for
#                                   # scripts: the kit's own sync uses it)
#
# It reports:
#   missing   a template heading or line the profile lacks. Add it from template.md
#             (its comment says what goes there) and fill it in, or write n/a.
#   move      the profile still has a "## Kit candidates" section, which now has its
#             own file (the project-profile skill, "The Kit candidates file").
#   comment   .claude/kit-candidates.md's format comment isn't this template's. The
#             newer of the two is right: with kit-dev up to date here, that's the
#             template's.
#   extra     a heading or line the template doesn't have. Kit skills never read it:
#             it's this repo's own, or a name the template has since changed. A note
#             only: it doesn't change the exit code.
#
# A heading is a "## " line; a label is a "- **Label:**" line under one. Comment blocks
# (lines starting with <!--) are skipped; a label's inline <!-- hint --> is not.
#
# The template is the one next to this script, so the answer is for that release of
# kit-dev. After an update, run the catalog's copy (check-installs.sh prints the
# command): a session that began before the update still holds the old release's files.
#
# It reads the files as they are in the working tree and changes nothing.
# Exit: 0 nothing missing; 1 something to do (the output says what); 2 the check
# couldn't run (no profile, no template, not in a git repo, a bad argument).
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
template=$here/template.md
cand_template=$here/kit-candidates-template.md

usage() { echo "usage: check-profile.sh [<profile> | --list <file>]" >&2; exit 2; }

# headings_and_labels <file>: "Heading" and "Heading → Label" lines, sorted.
headings_and_labels() {
	awk '
	/^[ \t]*<!--/ { if ($0 !~ /-->/) in_com = 1; next }
	in_com { if ($0 ~ /-->/) in_com = 0; next }
	/^## / { h = substr($0, 4); sub(/[ \t]+$/, "", h); print h; next }
	h != "" && /^- \*\*[^*]+:\*\*/ { l = $0; sub(/^- \*\*/, "", l); sub(/:\*\*.*/, "", l); print h " → " l }
	' "$1" | LC_ALL=C sort -u
}
# first_comment <file>: its first comment block (in a candidates file, the line format).
# The same one-liner as scripts/lib/repo.sh in the kit's repo, which doesn't ship:
# change the two together.
first_comment() { awk '/^[ \t]*<!--/ { c = 1 } c { print } c && /-->/ { exit }' "$1"; }

profile=""
if [ "${1:-}" = "--list" ]; then
	[ $# -eq 2 ] || usage
	[ -f "$2" ] || { echo "check-profile: no such file: $2" >&2; exit 2; }
	headings_and_labels "$2" || exit 2
	exit 0
fi
[ $# -le 1 ] || usage
case "${1:-}" in -*) usage ;; esac
if [ $# -eq 1 ]; then
	profile=$1
else
	root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "check-profile: run it inside a git repo, or name the profile" >&2; exit 2; }
	profile=$root/.claude/project-profile.md
fi
[ -f "$template" ] || { echo "check-profile: no template next to this script ($template)" >&2; exit 2; }
[ -f "$profile" ] || { echo "check-profile: no profile at $profile. Create it with the project-profile skill (Create)" >&2; exit 2; }
candidates=$(dirname "$profile")/kit-candidates.md

work=$(mktemp -d "${TMPDIR:-/tmp}/kit-check-profile.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
headings_and_labels "$template" >"$work/template.txt" || exit 2
headings_and_labels "$profile" >"$work/profile.txt" || exit 2
[ -s "$work/template.txt" ] || { echo "check-profile: the template has no headings ($template)" >&2; exit 2; }
missing=$(LC_ALL=C comm -23 "$work/template.txt" "$work/profile.txt")
extra=$(LC_ALL=C comm -13 "$work/template.txt" "$work/profile.txt")

# The old section isn't an extra heading: it has a move to make. Read from the parsed
# list, not the raw file: a heading inside a comment block isn't a section.
move=0
if grep -qx 'Kit candidates' "$work/profile.txt"; then
	move=1
	extra=$(printf '%s\n' "$extra" | grep -v '^Kit candidates\( → .*\)\{0,1\}$' || true)
fi
comment=0
if [ -f "$candidates" ] && [ -f "$cand_template" ] \
	&& [ "$(first_comment "$candidates")" != "$(first_comment "$cand_template")" ]; then
	comment=1
fi

echo "Profile:  $profile"
echo "Template: $template"
todo=0
if [ -n "$missing" ]; then
	todo=1
	printf '%s\n' "$missing" | sed 's/^/  missing: /'
fi
if [ $move -eq 1 ]; then
	todo=1
	echo "  move:    the \"## Kit candidates\" section, to $(basename "$candidates") next to the profile (the project-profile skill, \"The Kit candidates file\"). Only once this repo's kit-dev is 1.0.0 or later: an older wrap-up puts the section back"
fi
if [ $comment -eq 1 ]; then
	todo=1
	echo "  comment: $(basename "$candidates")'s format comment isn't the one in $cand_template. If this repo's kit-dev is up to date, replace it with that one; if not, update first"
fi
if [ -n "$extra" ]; then
	printf '%s\n' "$extra" | sed 's/^/  extra:   /'
	echo "  (extra: not in the template, so no kit skill reads it. Fine for this repo's own notes; a name the template changed needs moving to the new one.)"
fi
if [ $todo -eq 1 ]; then
	echo
	[ -z "$missing" ] || echo "Add each missing heading or line from the template (its comment says what goes there), then fill it in from the repo, or write n/a."
	exit 1
fi
echo
echo "✔ the profile has every heading and line the template has"
