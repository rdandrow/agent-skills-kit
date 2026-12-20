#!/usr/bin/env bash
# After a harvest merges: write, for each source repo, a patch that applies the
# harvest's decisions to its Kit candidates (.claude/kit-candidates.md), moves any
# candidates still in its profile into that file, and adds the template lines the
# profile lacks. The source repos are never changed: the patches go to the kit's
# gitignored .harvest-state/, and the user (or a session in that repo) applies them.
#
#   scripts/harvest-cleanup.sh [--pr <kit PR number>]
#
# Input: .harvest-state/<repo id>.decisions, written by the harvest skill (section 6),
# one decision per line, TAB-separated (lines starting with # are comments):
#   <KC-n, or the YYYY-MM-DD of an older line> <TAB> <status> <TAB> <words> <TAB> <summary>
#   - status: covered kit#<n> (or just "covered", with --pr), deferred (the kit is
#     waiting on a condition the harvest named), or declined
#   - words: a phrase from the line's target or lesson, to find an older line (required
#     with a date) and to check a KC line is still the one decided (optional with an ID)
#   - summary: for a covered line, the one-line text it shrinks to (optional: the
#     lesson's first sentence otherwise)
#
# A source with no decisions file still gets a patch when its profile has the old
# "## Kit candidates" section, or its candidates file's format comment isn't the
# template's: neither needs a harvest. That patch gives no older-format line an ID
# (an ID comes with [open], and only a harvest's decisions say which older lines
# aren't open any more).
#
# Apply a patch that moves the section only once that repo's kit-dev is 1.0.0 or
# later: an older wrap-up skill would put the section back.
#
# For each repo it reads the profile and the candidates file on the default branch
# (after a fetch, as harvest-scan.sh does) and builds the new version of each:
#   - a profile that still has a Kit candidates section loses it: its lines go to
#     the end of the candidates file, in order, each on one line, and its comment is
#     dropped. The file is created from kit-candidates-template.md (next to the
#     profile template) if the repo has none. A section with no lines, or with only
#     a sentence (such as "n/a"), is just removed. A line the file already has, word
#     for word, isn't moved again. A section with lines the parser didn't read is
#     left where it is, and reported
#   - each decided line gets its status; a covered one shrinks to
#     "- KC-n [covered kit#N] date (target): summary", plus "Local skill: <path>." when
#     the line named one, so the scan can chase it (deferred and declined keep their
#     evidence); a wrapped line becomes one line
#   - every older-format line gets the next free ID (one more than the highest in
#     the file and the section together), in the order they appear (the file's
#     first), and [open] unless it was decided
#   - two lines with one ID, in one place or one in each: the later-dated gets the
#     next free ID (on the same date, the later one; the file's lines come first)
#   - a format comment in the candidates file that differs from the template's is
#     replaced with it, and a missing one is added
#   - each template heading or line the profile lacks is added, with "TODO" in its
#     comment, for a session there to fill in
# A decision whose line can't be found (changed or removed since the harvest), or
# matches more than one line, is reported and not applied.
# A decision an earlier patch applied is recognised (the line has the decided status,
# and that date or ID; or, for a covered line the patch also renumbered, the decision's
# summary as its text, which is why a covered decision for a line that shares its ID
# should carry one) and changes nothing. When every decision in a file is like
# that, the run says the file is spent and names it: delete it then. This script
# doesn't (it changes nothing but its own patches).
#
# Output: .harvest-state/<repo id>.patch (both files in one patch), made against the
# default branch and checked to apply to it in a scratch copy. Its first line names that commit: if the branch has
# moved on before the patch is applied, run this again for a fresh one. Apply it from the repo, on a branch:
#   git -C <repo> apply <patch>
#
# Files can be moved for tests: HARVEST_SOURCES, HARVEST_STATE_DIR.
# Exit: 0 every decision applied (or nothing to do); 1 a decision couldn't be applied,
# or a source couldn't be patched (not a git repo, no profile, CRLF line endings, a
# section with lines the parser didn't read, a patch that doesn't apply); 2 the run
# couldn't start.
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
cand_template=$kit/plugins/kit-dev/skills/project-profile/kit-candidates-template.md
candidates=$kit/scripts/kit-candidates.sh
for tool in git python3; do
	command -v "$tool" >/dev/null || { echo "✘ harvest-cleanup: needs $tool" >&2; exit 2; }
done
[ -f "$sources" ] || { echo "✘ harvest-cleanup: no $sources" >&2; exit 2; }
for f in "$template" "$cand_template"; do
	[ -f "$f" ] || { echo "✘ harvest-cleanup: no $f" >&2; exit 2; }
done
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
	has_dec=0; [ ! -f "$decisions" ] || has_dec=1
	# An earlier run's patch is removed first: a run that fails, or finds nothing left
	# to do, must not leave one that no longer matches the decisions or the repo.
	rm -f "$state_dir/$id.patch"
	# A source with no decisions is looked at only for the one-time move, so one that
	# can't be read is nothing to report here (the scan reports it).
	root=$(git -C "$src" rev-parse --show-toplevel 2>/dev/null) || {
		[ $has_dec -eq 1 ] || continue
		echo "################ $name"; echo "  ✘ not a git repo"; status=1; any=1; continue
	}
	fetch_warn=""
	git -C "$root" fetch -q --all 2>/dev/null || fetch_warn="  ⚠ fetch failed; using local refs"
	base=$(default_branch "$root")
	if [ -z "$base" ] || ! git -C "$root" cat-file -e "$base:$PROFILE_PATH" 2>/dev/null; then
		[ $has_dec -eq 1 ] || continue
		echo "################ $name"; [ -z "$fetch_warn" ] || echo "$fetch_warn"
		echo "  ✘ no profile on ${base:-the default branch}"; status=1; any=1; continue
	fi
	had_section=0; ! profile_has_candidates "$root" "$base" || had_section=1
	if [ $has_dec -eq 0 ]; then
		# Nothing decided: only a section to move, or a format comment to bring up to
		# date, is this run's business.
		drift=0
		if git -C "$root" cat-file -e "$base:$CANDIDATES_PATH" 2>/dev/null \
			&& [ "$(git -C "$root" show "$base:$CANDIDATES_PATH" | first_comment)" != "$(first_comment "$cand_template")" ]; then
			drift=1
		fi
		[ $((had_section + drift)) -gt 0 ] || continue
		decisions=/dev/null
	fi
	any=1
	echo "################ $name"
	[ -z "$fetch_warn" ] || echo "$fetch_warn"
	echo "  base: $base"
	[ $has_dec -eq 1 ] || echo "  no decisions file: only the move out of the profile and the file's format comment (older-format lines keep no ID)"
	# a/ is the repo as it is on the base branch (the two files), b/ as it should be.
	d=$work/$id; mkdir -p "$d/a/.claude" "$d/b/.claude"
	git -C "$root" show "$base:$PROFILE_PATH" >"$d/a/$PROFILE_PATH"
	"$candidates" parse --lines <"$d/a/$PROFILE_PATH" >"$d/profile-rows.tsv"
	old_cand=""
	: >"$d/file-rows.tsv"
	if git -C "$root" cat-file -e "$base:$CANDIDATES_PATH" 2>/dev/null; then
		old_cand=$d/a/$CANDIDATES_PATH
		git -C "$root" show "$base:$CANDIDATES_PATH" >"$old_cand"
		"$candidates" parse --file --lines <"$old_cand" >"$d/file-rows.tsv"
	fi
	# A file with CRLF line endings would come out with every line changed.
	if grep -q "$(printf '\r')" "$d/a/$PROFILE_PATH" ${old_cand:+"$old_cand"}; then
		echo "  ✘ the profile or the candidates file has CRLF line endings, which this script would rewrite: convert the file there, or apply the report by hand"
		status=1; continue
	fi

	python3 - "$d/a/$PROFILE_PATH" "$old_cand" "$d/profile-rows.tsv" "$d/file-rows.tsv" "$decisions" \
		"$template" "$cand_template" "$pr" "$d/b/$PROFILE_PATH" "$d/b/$CANDIDATES_PATH" "$has_dec" <<'PY'
import re, shlex, sys, traceback

def crashed(kind, value, tb):
    # An unexpected error is "couldn't build" (exit 2), never "a decision failed" (1).
    traceback.print_exception(kind, value, tb)
    sys.exit(2)
sys.excepthook = crashed

(old_path, cand_path, prows_path, crows_path, dec_path, tpl_path, ctpl_path, pr,
 new_path, new_cand_path, has_dec) = sys.argv[1:12]
has_dec = has_dec == "1"
old = open(old_path).read().split("\n")
cand = open(cand_path).read().split("\n") if cand_path else None   # None: no file yet
tpl = open(tpl_path).read().split("\n")
ctpl = open(ctpl_path).read().split("\n")
warn = 0

def say(msg):
    print("  " + msg)

def report(msg):
    global warn
    warn = 1
    print("  ⚠ " + msg)

def blank(l):
    return l.strip() == ""

# Candidate rows, with their line ranges (1-based) in the file they're in: the
# candidates file's first, then the ones still in the profile's old section.
rows = []
def load(path, home):
    for line in open(path).read().split("\n"):
        if not line:
            continue
        f = line.split("\t")
        rows.append(dict(kind=f[0], id=f[1], status=f[2], date=f[3], target=f[4], lesson=f[5],
                         first=int(f[6]), last=int(f[7]), decided=None, new_id=None, home=home,
                         order=(0 if home == "file" else 1, int(f[6]))))
load(crows_path, "file")
load(prows_path, "profile")
# A line the file already has, word for word (a move by hand that stopped after the
# copy, a merge that brought the section back): the profile's copy goes with the
# section, and isn't moved, renumbered, or decided a second time.
def same(r):
    return (r["kind"], r["id"], r["status"], r["date"], r["target"], r["lesson"])
in_file = {same(r) for r in rows if r["home"] == "file"}
copies = [r for r in rows if r["home"] == "profile" and same(r) in in_file]
rows = [r for r in rows if not (r["home"] == "profile" and same(r) in in_file)]
for r in copies:
    what = r["id"] if r["kind"] == "KC" else (r["date"] if r["kind"] == "OLD" else repr(r["lesson"][:40]))
    say(f"{what}: the candidates file has this line already; the profile's copy isn't moved again")

# Decisions.
unplaced = {}   # (key, status) -> labels of decisions that match no line by words
n_new = n_already = 0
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
    # A covered decision that carries its summary: a line already covered by that PR
    # whose whole text is that summary is this decision, applied. Tried before the ID
    # or the date, which two lines can share (an ID used twice, one of them renumbered
    # by the patch): the summary says which is which, whatever order the decisions
    # come in.
    if st.startswith("covered") and summary and not (len(found) == 1 and found[0]["status"] != st):
        same_text = [r for r in rows if r["kind"] == "KC" and r["status"] == st and not r.get("claimed")
                     and (r["lesson"].strip() == summary or r["lesson"].startswith(summary + " Local skill:"))]
        if len(same_text) == 1:
            how = "" if key in (same_text[0]["id"], same_text[0]["date"]) else ", by its summary"
            say(f"{label}: already applied ({same_text[0]['id']} [{st}]{how})")
            same_text[0]["claimed"] = True
            n_already += 1
            continue
    if len(found) == 0:
        # Applied by an earlier patch: the older line now has an ID, or the covered line
        # was shrunk past the words. Same date (or ID) and the decided status: done.
        done = [r for r in rows if r["kind"] == "KC" and r["status"] == st and not r.get("claimed")
                and (r["id"] == key or r["date"] == key)]
        if len(done) > 1 and w:
            done = [r for r in done if has_words(r)] or done
        if len(done) == 1:
            say(f"{label}: already applied ({done[0]['id']} [{st}])")
            done[0]["claimed"] = True
            n_already += 1
            continue
        # Several lines of that date have that status and none holds the words (each
        # covered line shrank to its summary): which is which can't be told. Settled
        # below, by count.
        unplaced.setdefault((key, st), []).append(label)
        continue
    if len(found) > 1:
        report(f"{label}: matches {len(found)} lines; give more words; not applied")
        continue
    r = found[0]
    if r["decided"]:
        report(f"{label}: that line already has a decision ({r['decided'][0]}); not applied")
        continue
    if r["kind"] == "KC" and r["status"] == st and not r.get("claimed"):
        # Found by its ID, with the decided status: an earlier patch applied it. It
        # isn't shrunk or rewritten a second time.
        say(f"{label}: already applied ({r['id']} [{st}])")
        r["claimed"] = True
        n_already += 1
        continue
    r["decided"] = (st, summary)
    n_new += 1

# Decisions whose line can't be told apart from others of its date and status: if at
# least that many such lines exist that no other decision accounted for, each was
# applied. One short means a line changed or went since the harvest.
for (key, st), labels in unplaced.items():
    pool = [r for r in rows if r["kind"] == "KC" and r["status"] == st and not r.get("claimed")
            and (r["id"] == key or r["date"] == key)]
    if len(labels) <= len(pool):
        for label in labels:
            say(f"{label}: already applied (one of {len(pool)} [{st}] line(s) with that date or ID)")
        n_already += len(labels)
    else:
        for label in labels:
            report(f"{label}: no such line on the base branch (changed or removed since the harvest?); not applied")
if has_dec and n_already and not n_new and not warn:
    say(f"every decision in this file is already applied: it is spent. Delete it: rm {shlex.quote(dec_path)}")

# IDs: the next free number, for duplicates (later-dated, then later: the file's lines
# before the profile's) and older-format lines (in that same order).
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
        group.sort(key=lambda r: (r["date"], r["order"]))
        both = " (in the profile and in the candidates file)" if len({r["home"] for r in group}) > 1 else ""
        for r in group[1:]:
            r["new_id"] = f"KC-{next_id}"; next_id += 1
            say(f"{key} was used twice{both}: the {r['date']} line becomes {r['new_id']}")
# Only with a harvest's decisions: an ID comes with a status, and without them an
# older line an earlier harvest decided would come out [open].
for r in sorted((r for r in rows if r["kind"] == "OLD" and has_dec), key=lambda r: r["order"]):
    r["new_id"] = f"KC-{next_id}"; next_id += 1
unnumbered = sum(1 for r in rows if r["kind"] == "OLD" and not has_dec)
if unnumbered:
    say(f"{unnumbered} older-format line(s) keep no ID: a run with a harvest's decisions gives them one")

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

edits = []     # the profile: (first line, last line, replacement lines): replace that range
c_edits = []   # the candidates file, the same way
moved = []     # the lines that leave the profile's old section for the file, in order
for r in rows:
    rid = r["new_id"] or r["id"]
    line = None
    if r["kind"] == "BAD":
        pass
    elif r["decided"]:
        st, summary = r["decided"]
        text = (summary or first_sentence(r["lesson"])) if st.startswith("covered") else r["lesson"]
        if st.startswith("covered"):
            # A covered line that names a local skill keeps the path: the scan uses it to
            # flag the skill the kit replaced until it's deleted, or trimmed and listed.
            local = re.search(r"\.claude/skills/[A-Za-z0-9_-]+", r["lesson"])
            if local and local.group(0) not in text:
                text = text.rstrip() + f" Local skill: {local.group(0)}/."
        line = f"- {rid} [{st}] {r['date']} ({r['target']}): {text}"
        was = r["id"] if r["kind"] == "KC" else f"{r['date']} ({r['target'][:30]})"
        say(f"{was} → {rid} [{st}]")
    elif r["kind"] == "OLD" and r["new_id"]:
        line = f"- {rid} [open] {r['date']} ({r['target']}): {r['lesson']}"
        say(f"{r['date']} ({r['target'][:30]}) → {rid} [open]")
    elif r["new_id"]:
        line = f"- {rid} [{r['status']}] {r['date']} ({r['target']}): {r['lesson']}"
    if r["home"] == "file":
        if line is not None:
            c_edits.append((r["first"], r["last"], [line]))
    elif line is not None:
        moved.append(line)
    elif r["kind"] == "BAD":
        # As written, without its indent: indented, it would read as part of the line
        # above it in the file.
        moved.append(r["lesson"].lstrip())
    elif r["kind"] == "OLD":
        moved.append(f"- {r['date']} ({r['target']}): {r['lesson']}")
    else:
        moved.append(f"- {r['id']} [{r['status']}] {r['date']} ({r['target']}): {r['lesson']}")
bad = sum(1 for r in rows if r["kind"] == "BAD" and r["home"] == "file")
if bad:
    # A note about the repo's own text, not a decision that failed: no exit 1.
    say(f"⚠ {bad} malformed line(s) in Kit candidates left as they are (scripts/kit-candidates.sh parse --file shows them)")

# Headings and labels, outside comment blocks (the rules scripts/skill-contract.awk and
# the shipped check-profile.sh's headings_and_labels use; change all three together).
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

# A file's first comment block: (first line, last line), or (None, None).
def first_comment(lines):
    for i, l in enumerate(lines, 1):
        if re.match(r"^[ \t]*<!--", l):
            j = i
            while "-->" not in lines[j - 1] and j < len(lines):
                j += 1
            return i, j
    return None, None
# The candidates template's comment (the line format).
ti, tj = first_comment(ctpl)
tpl_comment = ctpl[ti - 1:tj] if ti else []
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
        inserts.append((after, [tpl_line[(h, lab)] for lab in missing]))
    else:
        # No labels yet (a section of prose, such as Stack): after its last non-blank
        # line, past a blank one, as the template orders them. Right under the heading,
        # prose that follows would read as part of the new bullet.
        start = dict(o_heads)[h]
        later = [i for _, i in o_heads if i > start]
        after = (later[0] - 1) if later else len(old)
        while after > start and not old[after - 1].strip():
            after -= 1
        inserts.append((after, [""] + [tpl_line[(h, lab)] for lab in missing]))
    for lab in missing:
        say(f"template: added {h} → {lab} (TODO)")

# apply(lines, edits, inserts): the new lines. Inserts at the same line keep the order
# they were made in (template order); everything is applied from the bottom up, so
# earlier line numbers stay valid.
def apply(lines, edits, inserts):
    merged = {}
    for a, ls in inserts:
        merged.setdefault(a, []).extend(ls)
    new = list(lines)
    changes = [(a, b, repl, "edit") for a, b, repl in edits] + [(a, a, ls, "insert") for a, ls in sorted(merged.items())]
    for a, b, repl, kind in sorted(changes, key=lambda c: (c[0], 0 if c[3] == "edit" else 1), reverse=True):
        if kind == "edit":
            new[a - 1:b] = repl
        else:
            new[a:a] = repl
    return new

# The profile's old Kit candidates section goes: heading, comment, and lines, up to
# the next heading. Its lines are in `moved`.
sec = next((i for h, i in o_heads if h == "Kit candidates"), None)
if sec:
    nxt = next((i for _, i in o_heads if i > sec), None)
    end = (nxt - 1) if nxt else len(old)
    # Every line of the section must be one the parser read (a row, or a copy dropped
    # above), a comment, a blank, or "none yet". Anything else would be deleted
    # without being moved: leave the section where it is instead.
    read = set()
    for r in [r for r in rows if r["home"] == "profile"] + copies:
        read.update(range(r["first"], r["last"] + 1))
    unread, in_com = 0, False
    for i in range(sec + 1, end + 1):
        l = old[i - 1]
        if in_com:
            in_com = "-->" not in l
        elif re.match(r"^[ \t]*<!--", l):
            in_com = "-->" not in l
        elif not (blank(l) or re.match(r"^[ \t]*none yet[ \t.]*$", l) or i in read):
            unread += 1
    profile_bad = [r for r in rows if r["kind"] == "BAD" and r["home"] == "profile"]
    if unread:
        report(f"the profile's Kit candidates section has {unread} line(s) the parser didn't read; the section is left where it is (move it by hand)")
        moved = []
    else:
        if moved and len(profile_bad) == len(moved) and not any(re.match(r"^[ \t]*[-*] ", r["lesson"]) for r in profile_bad):
            # Not candidates, and nothing that tried to be one: a sentence saying the
            # section doesn't apply. It goes with the section; no file is made for it.
            say(f"Kit candidates: the profile's section held only a note ({moved[0][:60]!r}); removed with it")
            moved = []
        elif profile_bad:
            say(f"⚠ {len(profile_bad)} malformed line(s) moved as written (scripts/kit-candidates.sh parse --file shows them)")
        edits.append((sec, end, []))
        if moved:
            say(f"Kit candidates: {len(moved)} line(s) moved from the profile to .claude/kit-candidates.md")
        elif not profile_bad:
            say("Kit candidates: the profile's section had no lines; removed")
new = apply(old, edits, inserts)
if sec:
    # The section was usually the last one: end the file with one newline.
    while new and blank(new[-1]):
        new.pop()
    new.append("")
open(new_path, "w").write("\n".join(new))

# The candidates file: the one the repo has, or the template when lines arrive and
# there is none.
new_cand = None
if cand is not None:
    c_inserts = []
    ci, cj = first_comment(cand)
    if tpl_comment and ci is None:
        if cand[0].startswith("# "):
            c_inserts.append((1, [""] + tpl_comment))
        else:
            c_inserts.append((0, tpl_comment + [""]))
        say("kit-candidates.md: added the format comment")
    elif tpl_comment and cand[ci - 1:cj] != tpl_comment:
        c_edits.append((ci, cj, tpl_comment))
        say("kit-candidates.md: replaced the format comment with the template's")
    new_cand = apply(cand, c_edits, c_inserts)
elif moved:
    new_cand = list(ctpl)
    say("kit-candidates.md: created from the template")
if moved:
    # After the last line there, in place of a "none yet".
    while new_cand and blank(new_cand[-1]):
        new_cand.pop()
    if new_cand and re.match(r"^[ \t]*none yet[ \t.]*$", new_cand[-1]):
        new_cand.pop()
        while new_cand and blank(new_cand[-1]):
            new_cand.pop()
    if new_cand and not re.match(r"^([-*] |[ \t]+\S)", new_cand[-1]):
        new_cand.append("")
    new_cand += moved + [""]
if new_cand is not None:
    open(new_cand_path, "w").write("\n".join(new_cand))
sys.exit(1 if warn else 0)
PY
	rc=$?
	[ $rc -le 1 ] || { echo "  ✘ couldn't build the new profile (exit $rc)"; status=1; continue; }
	[ $rc -eq 0 ] || status=1
	if diff -r "$d/a" "$d/b" >/dev/null 2>&1; then
		echo "  nothing to change"
		continue
	fi

	# The patch, relative to the repo root, and proven to apply to the base version.
	# Without the user's git config (mnemonicPrefix, noprefix, an external diff), so
	# the a/ and b/ prefixes the next line relies on are the defaults. A file only b/
	# has (a new candidates file) is named b/ on both sides of its "diff --git" line.
	(cd "$d" && GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git diff --no-index --no-color --no-ext-diff \
		--src-prefix=a/ --dst-prefix=b/ a b) >"$d/patch" 2>/dev/null
	sed -i.bak -e 's#^diff --git a/[ab]/#diff --git a/#; s# b/b/\.claude# b/.claude#; s#^--- a/a/#--- a/#; s#^+++ b/b/#+++ b/#' "$d/patch"
	cp -R "$d/a" "$d/check"
	if ! (cd "$d/check" && GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git apply "$d/patch") || ! diff -r "$d/check" "$d/b" >/dev/null 2>&1; then
		echo "  ✘ the patch doesn't apply cleanly to $base; not written"; status=1; continue
	fi
	mkdir -p "$state_dir"
	# The base commit first: whoever applies it can tell whether the repo moved on (git
	# apply skips text before the first diff header).
	{ echo "# base: $(git -C "$root" rev-parse "$base") ($base), $(date +%Y-%m-%d)"; cat "$d/patch"; } >"$state_dir/$id.patch"
	echo "  patch: $state_dir/$id.patch"
	echo "    apply it on a branch: git -C $root apply $state_dir/$id.patch"
	[ $had_section -eq 0 ] || echo "    it moves Kit candidates out of the profile: first make sure this repo's kit-dev is 1.0.0 or later (scripts/sync-installs.sh), or an older wrap-up puts the section back"
done <"$sources"

[ $any -eq 1 ] || echo "No decisions files in $state_dir, and no source with Kit candidates still in its profile: run a harvest first (its section 6 writes the decisions)."
exit $status
