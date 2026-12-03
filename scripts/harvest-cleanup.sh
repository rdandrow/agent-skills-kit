#!/usr/bin/env bash
# After a harvest merges: write, for each source repo, a patch for its profile that
# applies the harvest's decisions to its Kit candidates and adds the template lines it
# lacks. The source repos are never changed: the patches go to the kit's gitignored
# .harvest-state/, and the user (or a session in that repo) applies them.
#
#   scripts/harvest-cleanup.sh [--pr <kit PR number>]
#
# Input: .harvest-state/<repo id>.decisions, written by the harvest skill (section 6),
# one decision per line, TAB-separated (lines starting with # are comments):
#   <KC-n, or the YYYY-MM-DD of an older line> <TAB> <status> <TAB> <words> <TAB> <summary>
#   - status: covered kit#<n> (or just "covered", with --pr), deferred, or declined
#   - words: a phrase from the line's target or lesson, to find an older line (required
#     with a date) and to check a KC line is still the one decided (optional with an ID)
#   - summary: for a covered line, the one-line text it shrinks to (optional: the
#     lesson's first sentence otherwise)
#
# For each repo it reads the profile on the default branch (after a fetch, as
# harvest-scan.sh does) and builds the new version:
#   - each decided line gets its status; a covered one shrinks to
#     "- KC-n [covered kit#N] date (target): summary" (deferred and declined keep their
#     evidence); a wrapped line becomes one line
#   - every older-format line gets the next free ID (one more than the highest), in
#     the order they appear, and [open] unless it was decided
#   - two lines with one ID: the later-dated (then the later) gets the next free ID
#   - an older Kit candidates comment (no KC-<n>) is replaced with the template's
#   - each template heading or line the profile lacks is added, with "TODO" in its
#     comment, for a session there to fill in
# A decision whose line can't be found (changed or removed since the harvest), or
# matches more than one line, is reported and not applied.
#
# Output: .harvest-state/<repo id>.patch, made against the default branch and checked
# to apply to it in a scratch copy. Its first line names that commit: if the branch has
# moved on before the patch is applied, run this again for a fresh one. Apply it from the repo, on a branch:
#   git -C <repo> apply <patch>
#
# Files can be moved for tests: HARVEST_SOURCES, HARVEST_STATE_DIR.
# Exit: 0 every decision applied (or nothing to do); 1 a decision couldn't be applied;
# 2 the run couldn't start.
set -uo pipefail

pr=""
while [ $# -gt 0 ]; do
	case "$1" in
		--pr) [ $# -ge 2 ] && [[ "$2" =~ ^[0-9]+$ ]] || { echo "usage: harvest-cleanup.sh [--pr <kit PR number>]" >&2; exit 2; }
		      pr=$2; shift 2 ;;
		*) echo "usage: harvest-cleanup.sh [--pr <kit PR number>]" >&2; exit 2 ;;
	esac
done

kit=$(cd "$(dirname "$0")/.." && pwd)
sources=${HARVEST_SOURCES:-$kit/.harvest-sources}
state_dir=${HARVEST_STATE_DIR:-$kit/.harvest-state}
template=$kit/plugins/kit-dev/skills/project-profile/template.md
candidates=$kit/scripts/kit-candidates.sh
for tool in git python3; do
	command -v "$tool" >/dev/null || { echo "✘ harvest-cleanup: needs $tool" >&2; exit 2; }
done
[ -f "$sources" ] || { echo "✘ harvest-cleanup: no $sources" >&2; exit 2; }
# shellcheck source=scripts/lib/repo.sh
. "$kit/scripts/lib/repo.sh"

work=$(mktemp -d "${TMPDIR:-/tmp}/kit-cleanup.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
status=0 any=0
while read -r src _; do
	case "$src" in '' | '#'*) continue ;; esac
	src=${src/#\~/$HOME}
	name=$(basename "$src")
	# The same id harvest-scan.sh gives this source's .tips: from the path as written.
	id=$(state_id "$src")
	decisions=$state_dir/$id.decisions
	[ -f "$decisions" ] || continue
	# An earlier run's patch is removed first: a run that fails must not leave one that
	# no longer matches the decisions or the repo.
	rm -f "$state_dir/$id.patch"
	root=$(git -C "$src" rev-parse --show-toplevel 2>/dev/null) || { echo "################ $name"; echo "  ✘ not a git repo"; status=1; continue; }
	any=1
	echo "################ $name"
	git -C "$root" fetch -q --all 2>/dev/null || echo "  ⚠ fetch failed; using local refs"
	base=$(default_branch "$root")
	if [ -z "$base" ] || ! git -C "$root" cat-file -e "$base:.claude/project-profile.md" 2>/dev/null; then
		echo "  ✘ no profile on ${base:-the default branch}"; status=1; continue
	fi
	echo "  base: $base"
	d=$work/$id; mkdir -p "$d"
	git -C "$root" show "$base:.claude/project-profile.md" >"$d/old.md"
	"$candidates" parse --lines <"$d/old.md" >"$d/rows.tsv"

	python3 - "$d/old.md" "$d/rows.tsv" "$decisions" "$template" "$pr" "$d/new.md" <<'PY'
import re, sys, traceback

def crashed(kind, value, tb):
    # An unexpected error is "couldn't build" (exit 2), never "a decision failed" (1).
    traceback.print_exception(kind, value, tb)
    sys.exit(2)
sys.excepthook = crashed

old_path, rows_path, dec_path, tpl_path, pr, new_path = sys.argv[1:7]
old = open(old_path).read().split("\n")
tpl = open(tpl_path).read().split("\n")
warn = 0

def say(msg):
    print("  " + msg)

def report(msg):
    global warn
    warn = 1
    print("  ⚠ " + msg)

# Candidate rows, with their line ranges (1-based).
rows = []
for line in open(rows_path).read().split("\n"):
    if not line:
        continue
    f = line.split("\t")
    rows.append(dict(kind=f[0], id=f[1], status=f[2], date=f[3], target=f[4], lesson=f[5],
                     first=int(f[6]), last=int(f[7]), decided=None, new_id=None))

# Decisions.
STATUS = re.compile(r"^(covered( kit#[0-9]+)?|deferred|declined)$")
for n, line in enumerate(open(dec_path).read().split("\n"), 1):
    if not line.strip() or line.startswith("#"):
        continue
    f = line.split("\t") + ["", "", ""]
    key, st, words, summary = f[0].strip(), f[1].strip(), f[2].strip(), f[3].strip()
    label = f"decision line {n} ({key} {words[:40]!r})" if words else f"decision line {n} ({key})"
    if not STATUS.match(st):
        report(f"{label}: unknown status {st!r} (covered kit#N, deferred, declined)")
        continue
    if st == "covered":
        if not pr:
            report(f"{label}: 'covered' needs the kit PR: pass --pr, or write covered kit#N")
            continue
        st = f"covered kit#{pr}"
    w = words.lower()
    def has_words(r):
        return w in (r["target"] + " " + r["lesson"]).lower()
    if re.match(r"^KC-[0-9]+$", key):
        found = [r for r in rows if r["kind"] == "KC" and r["id"] == key]
        if w:
            found = [r for r in found if has_words(r)]
    elif re.match(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$", key):
        if not w:
            report(f"{label}: an older line needs words from its lesson to be found")
            continue
        found = [r for r in rows if r["kind"] == "OLD" and r["date"] == key and has_words(r)]
    else:
        report(f"{label}: the key must be KC-n or a YYYY-MM-DD date")
        continue
    if len(found) == 0:
        # Applied by an earlier patch: the older line now has an ID, or the covered line
        # was shrunk past the words. Same date (or ID) and the decided status: done.
        done = [r for r in rows if r["kind"] == "KC" and r["status"] == st
                and (r["id"] == key or r["date"] == key)]
        if len(done) > 1 and w:
            done = [r for r in done if has_words(r)] or done
        if len(done) == 1:
            say(f"{label}: already applied ({done[0]['id']} [{st}])")
            continue
        report(f"{label}: no such line on the base branch (changed or removed since the harvest?); not applied")
        continue
    if len(found) > 1:
        report(f"{label}: matches {len(found)} lines; give more words; not applied")
        continue
    r = found[0]
    if r["decided"]:
        report(f"{label}: that line already has a decision ({r['decided'][0]}); not applied")
        continue
    r["decided"] = (st, summary)

# IDs: the next free number, for duplicates (later-dated, then later in the file) and
# older-format lines (in file order).
# Every number in use counts, a malformed line's "- KC-n …" included, so none is reused.
ids = [int(r["id"][3:]) for r in rows if r["kind"] == "KC"]
ids += [int(m.group(1)) for r in rows if r["kind"] == "BAD" for m in [re.match(r"^- KC-([0-9]+)", r["lesson"])] if m]
next_id = (max(ids) if ids else 0) + 1
groups = {}
for r in rows:
    if r["kind"] == "KC":
        groups.setdefault(r["id"], []).append(r)
for key, group in groups.items():
    if len(group) > 1:
        group.sort(key=lambda r: (r["date"], r["first"]))
        for r in group[1:]:
            r["new_id"] = f"KC-{next_id}"; next_id += 1
            say(f"{key} was used twice: the {r['date']} line becomes {r['new_id']}")
for r in sorted((r for r in rows if r["kind"] == "OLD"), key=lambda r: r["first"]):
    r["new_id"] = f"KC-{next_id}"; next_id += 1

ABBREV = re.compile(r"(?:\b(?:e\.g|i\.e|etc|vs|cf|approx|incl|no)\.)$", re.I)
def first_sentence(text):
    # Without the Evidence part, then up to the first full stop that isn't an
    # abbreviation, closing marks after it (**, ), quotes) included.
    text = re.split(r"\s*\bEvidence:", text, maxsplit=1)[0].rstrip(" ;,")
    for m in re.finditer(r"[.!?][*_)\"'`]*(?=\s|$)", text):
        head = text[:m.end()]
        if not ABBREV.search(text[:m.start() + 1]):
            return head
    return text

edits = []   # (first line, last line, replacement lines): replace that range
for r in rows:
    if r["kind"] == "BAD":
        continue
    rid = r["new_id"] or r["id"]
    if r["decided"]:
        st, summary = r["decided"]
        text = (summary or first_sentence(r["lesson"])) if st.startswith("covered") else r["lesson"]
        line = f"- {rid} [{st}] {r['date']} ({r['target']}): {text}"
        was = r["id"] if r["kind"] == "KC" else f"{r['date']} ({r['target'][:30]})"
        say(f"{was} → {rid} [{st}]")
    elif r["kind"] == "OLD":
        line = f"- {rid} [open] {r['date']} ({r['target']}): {r['lesson']}"
        say(f"{r['date']} ({r['target'][:30]}) → {rid} [open]")
    elif r["new_id"]:
        line = f"- {rid} [{r['status']}] {r['date']} ({r['target']}): {r['lesson']}"
    else:
        continue
    edits.append((r["first"], r["last"], [line]))
bad = sum(1 for r in rows if r["kind"] == "BAD")
if bad:
    # A note about the repo's own text, not a decision that failed: no exit 1.
    say(f"⚠ {bad} malformed line(s) in Kit candidates left as they are (scripts/kit-candidates.sh parse shows them)")

# Headings and labels, outside comment blocks (the rules scripts/skill-contract.awk and
# sync-installs.sh's headings_and_labels use; change all three together).
def structure(lines):
    heads, labels, in_com, h = [], {}, False, None
    for i, l in enumerate(lines, 1):
        if in_com:
            if "-->" in l: in_com = False
            continue
        if re.match(r"^[ \t]*<!--", l):
            if "-->" not in l: in_com = True
            continue
        if l.startswith("## "):
            h = l[3:].rstrip(); heads.append((h, i)); labels.setdefault(h, [])
            continue
        m = re.match(r"^- \*\*([^*]+):\*\*", l)
        if h and m:
            labels[h].append((m.group(1), i))
    return heads, labels

# The template's Kit candidates comment (the line format).
def section_comment(lines):
    start = next((i for i, l in enumerate(lines, 1) if l.rstrip() == "## Kit candidates"), None)
    if start is None:
        return None, None, None
    for i in range(start + 1, len(lines) + 1):
        l = lines[i - 1]
        if l.startswith("## "):
            break
        if re.match(r"^[ \t]*<!--", l):
            j = i
            while "-->" not in lines[j - 1] and j < len(lines):
                j += 1
            return start, i, j
    return start, None, None
_, ti, tj = section_comment(tpl)
tpl_comment = tpl[ti - 1:tj] if ti else []
t_heads, t_labels = structure(tpl)
o_heads, o_labels = structure(old)
o_names = [h for h, _ in o_heads]
tpl_line = {}
for h, ls in t_labels.items():
    for lab, i in ls:
        tpl_line[(h, lab)] = tpl[i - 1].replace("<!--", "<!-- TODO:", 1) if "<!--" in tpl[i - 1] else tpl[i - 1] + " <!-- TODO -->"
inserts = []  # (after line, lines)
for h, ti in t_heads:
    want = [lab for lab, _ in t_labels.get(h, [])]
    if h not in o_names:
        # A whole section: before the next template heading the profile has, else at the end.
        later = [name for name, _ in t_heads[[x for x, _ in t_heads].index(h) + 1:] if name in o_names]
        at = (dict(o_heads)[later[0]] - 1) if later else len(old)
        block = ["## " + h, ""] + [tpl_line[(h, lab)] for lab in want] + [""]
        if h == "Kit candidates":
            block = ["## " + h, ""] + tpl_comment + ["", "none yet", ""]
        inserts.append((at, block))
        say(f"template: added section {h} ({len(want)} line(s), TODO)")
        continue
    have = [lab for lab, _ in o_labels.get(h, [])]
    missing = [lab for lab in want if lab not in have]
    if not missing:
        continue
    if o_labels.get(h):
        # After the last label and any indented lines that continue it (sub-bullets).
        after = o_labels[h][-1][1]
        while after < len(old) and re.match(r"^[ \t]+\S", old[after]):
            after += 1
    else:
        after = dict(o_heads)[h] + 1
    inserts.append((after, [tpl_line[(h, lab)] for lab in missing]))
    for lab in missing:
        say(f"template: added {h} → {lab} (TODO)")

# The Kit candidates comment: replace an older one (no KC-<n>), add one if missing.
start, ci, cj = section_comment(old)
if start and tpl_comment:
    if ci is None:
        inserts.append((start, [""] + tpl_comment))
        say("Kit candidates: added the format comment")
    elif not any("KC-<n>" in l for l in old[ci - 1:cj]):
        edits.append((ci, cj, tpl_comment))
        say("Kit candidates: replaced the older format comment")

# Inserts at the same line keep the order they were made in (template order).
merged = {}
for a, ls in inserts:
    merged.setdefault(a, []).extend(ls)
inserts = sorted(merged.items())
# Apply from the bottom up, so earlier line numbers stay valid.
new = list(old)
changes = [(a, b, repl, "edit") for a, b, repl in edits] + [(a, a, ls, "insert") for a, ls in inserts]
for a, b, repl, kind in sorted(changes, key=lambda c: (c[0], 0 if c[3] == "edit" else 1), reverse=True):
    if kind == "edit":
        new[a - 1:b] = repl
    else:
        new[a:a] = repl
open(new_path, "w").write("\n".join(new))
sys.exit(1 if warn else 0)
PY
	rc=$?
	[ $rc -le 1 ] || { echo "  ✘ couldn't build the new profile (exit $rc)"; status=1; continue; }
	[ $rc -eq 0 ] || status=1
	if cmp -s "$d/old.md" "$d/new.md"; then
		echo "  nothing to change"
		continue
	fi

	# The patch, relative to the repo root, and proven to apply to the base version.
	mkdir -p "$d/a/.claude" "$d/b/.claude"
	cp "$d/old.md" "$d/a/.claude/project-profile.md"; cp "$d/new.md" "$d/b/.claude/project-profile.md"
	# Without the user's git config (mnemonicPrefix, noprefix, an external diff), so
	# the a/ and b/ prefixes the next line relies on are the defaults.
	(cd "$d" && GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git diff --no-index --no-color --no-ext-diff \
		--src-prefix=a/ --dst-prefix=b/ a/.claude/project-profile.md b/.claude/project-profile.md) >"$d/patch" 2>/dev/null
	sed -i.bak -e 's#^diff --git a/a/#diff --git a/#; s# b/b/\.claude# b/.claude#; s#^--- a/a/#--- a/#; s#^+++ b/b/#+++ b/#' "$d/patch"
	mkdir -p "$d/check/.claude" && cp "$d/old.md" "$d/check/.claude/project-profile.md"
	if ! (cd "$d/check" && GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git apply "$d/patch" && cmp -s .claude/project-profile.md "$d/new.md"); then
		echo "  ✘ the patch doesn't apply cleanly to $base; not written"; status=1; continue
	fi
	mkdir -p "$state_dir"
	# The base commit first: whoever applies it can tell whether the repo moved on (git
	# apply skips text before the first diff header).
	{ echo "# base: $(git -C "$root" rev-parse "$base") ($base), $(date +%Y-%m-%d)"; cat "$d/patch"; } >"$state_dir/$id.patch"
	echo "  patch: $state_dir/$id.patch"
	echo "    apply it on a branch: git -C $root apply $state_dir/$id.patch"
done <"$sources"

[ $any -eq 1 ] || echo "No decisions files in $state_dir: run a harvest first (its section 6 writes them)."
exit $status
