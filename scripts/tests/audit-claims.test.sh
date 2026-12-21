#!/usr/bin/env bash
# Cases for scripts/audit-claims.sh, against a throwaway kit with a bare remote that
# holds a pull ref, a stub `gh` that prints the JSON a case gives it, and scratch
# stamps, review rounds, and terms: no case reaches GitHub or the real ones.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
command -v jq >/dev/null || { if [ -n "${CI:-}" ]; then echo "  ✘ these cases need jq"; exit 2; fi; echo "  ⚠ skipped: these cases need jq"; exit 0; }

term="zeta""quux"
export FORBIDDEN_TERMS_FILE=$T/terms KIT_EVAL_STAMPS=$T/stamps KIT_REVIEW_STAMPS=$T/review-stamps
echo "$term" >"$FORBIDDEN_TERMS_FILE"
other="nothing""here"
echo "$other" >"$T/terms2"
unset KIT_AUDIT_REMOTE

# The kit: one plugin with a suite of one case, one with none, a cross-plugin suite of two.
kit=$T/kit
mkdir -p "$kit/scripts/lib" "$kit/plugins/alpha/.claude-plugin" "$kit/plugins/alpha/skills/a" \
	"$kit/plugins/alpha/evals/one-case" "$kit/plugins/beta/skills/b" "$kit/evals/x-case" "$kit/evals/y-case"
cp "$KIT/scripts/audit-claims.sh" "$KIT/scripts/scan-terms.sh" "$KIT/scripts/review-stamp.sh" "$kit/scripts/" || exit 2
cp "$KIT/scripts/lib/eval-stamp.sh" "$kit/scripts/lib/" || exit 2
echo '{"name": "alpha", "version": "1.0.0"}' >"$kit/plugins/alpha/.claude-plugin/plugin.json"
echo "# changes" >"$kit/plugins/alpha/CHANGELOG.md"
printf -- '---\nname: a\ndescription: does a thing\n---\nbody\n' >"$kit/plugins/alpha/skills/a/SKILL.md"
printf -- '---\nname: b\ndescription: does another\n---\nbody\n' >"$kit/plugins/beta/skills/b/SKILL.md"
echo "prompt" >"$kit/plugins/alpha/evals/one-case/prompt.md"
echo "prompt" >"$kit/evals/x-case/prompt.md"
echo "prompt" >"$kit/evals/y-case/prompt.md"
git init -q --bare "$T/remote.git"
(
	cd "$kit" && git init -q -b main . && git add -A && git commit -q -m "base" \
		&& git remote add origin "$T/remote.git" && git push -q origin main \
		&& git switch -q -c feature/change \
		&& echo "a term: $term" >note.txt && git add -A && git commit -q -m "add a note" \
		&& git rm -q note.txt && git commit -q -m "drop the note" \
		&& echo "more" >>plugins/alpha/skills/a/SKILL.md && git commit -q -am "change the skill" \
		&& git push -q origin feature/change \
		&& git push -q origin feature/change:refs/pull/7/head \
		&& git switch -q main
) || { echo "  ✘ the fixture kit couldn't be built"; exit 2; }
head=$(git -C "$kit" rev-parse feature/change)
named=$(git -C "$kit" rev-parse --short=7 feature/change)
claims=$kit/scripts/audit-claims.sh

cat >"$T/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$STUB_GH_ARGS"
[ "${STUB_GH_RC:-0}" = 0 ] || { echo "stub: no such pull request" >&2; exit "$STUB_GH_RC"; }
cat "$STUB_JSON"
STUB
chmod +x "$T/gh"
export KIT_AUDIT_GH=$T/gh KIT_AUDIT_REPO=acme/kit STUB_GH_ARGS=$T/gh-args STUB_JSON=$T/pr.json
unset STUB_GH_RC

# pr_json [<jq filter that edits the default PR>]
pr_json() {
	jq -n --arg head "$head" --arg named "$named" '{
		title: "A change", body: ("Reviewed at " + $named + ". bodyonlyword"),
		baseRefName: "main", headRefName: "feature/change", headRefOid: $head, isCrossRepository: false,
		statusCheckRollup: [
			{__typename: "CheckRun", name: "Kit checks", status: "COMPLETED", conclusion: "SUCCESS"},
			{__typename: "CheckRun", name: "Script tests (macOS)", status: "COMPLETED", conclusion: "SUCCESS"},
			{__typename: "CheckRun", name: "Release tags", status: "COMPLETED", conclusion: "SKIPPED"},
			{__typename: "StatusContext", context: "legacy/status", state: "SUCCESS"}]}
		| '"${1:-.}" >"$STUB_JSON"
}
stamp() { # the stamp for alpha at the head
	mkdir -p "$KIT_EVAL_STAMPS"
	(
		cd "$kit" || exit 1
		# shellcheck source=scripts/lib/eval-stamp.sh
		. scripts/lib/eval-stamp.sh
		echo "$(eval_content_id "$head" alpha) 2026-01-02 model=sonnet judge=sonnet runs=3 claude=9.9.9"
	) >"$KIT_EVAL_STAMPS/alpha"
}
run() { "$claims" "$@"; }
# One commit in the range adds the term, so the commits scan finds it with the first
# terms file. The cases about everything else use a terms file that names nothing here.
clean() { FORBIDDEN_TERMS_FILE=$T/terms2 run "$@"; }
with() { pr_json "$1"; shift; clean "$@"; }   # <jq filter> <args...>

# --- everything holds --------------------------------------------------------------------------
pr_json; stamp
t  "every check holds: exit 0"                          0 '✔ Kit checks: SUCCESS'                       clean 7
t  "…the head and the base are named"                   0 "head $named \\(feature/change\\), base origin/main" clean 7
t  "…a check that isn't required and passed is listed"  0 '· Script tests \(macOS\): SUCCESS \(not required\)$' clean 7
t  "…the job skipped on every PR is listed, not judged" 0 '· Release tags: SKIPPED \(not required; skipped on every PR\)$' clean 7
t  "…a status context is read too"                      0 '· legacy/status: SUCCESS \(not required\)$'     clean 7
t  "…the changed suite is stamped"                      0 '✔ alpha: stamped 2026-01-02 model=sonnet'     clean 7
t  "…a suite the branch left alone is unchanged"        0 '· cross-plugin: unchanged since the base'      clean 7
t  "…a commit the body mentions is marked"                 0 "· $named [0-9-]+ [0-9:]+ change the skill \\[mentioned in the body\\]" clean 7
t  "…with its time, to set beside the review rounds"   0 "· $named [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} change" clean 7
t  "…and one it doesn't mention"                        0 'drop the note \[NOT mentioned in the body\]'       clean 7
tn "…the body is never printed"                         0 'bodyonlyword'                                 clean 7
asked() { clean 7 >/dev/null; cat "$STUB_GH_ARGS"; }
t  "…the stub is asked for that PR in that repo"        0 '^pr view 7 --repo acme/kit --json '           asked
unchanged() { clean 7 >/dev/null; git -C "$kit" status --porcelain; git -C "$kit" branch --format='%(refname:short)' | tr '\n' ' '; }
t  "…and nothing in the checkout changes"               0 '^feature/change main $'                       unchanged

# --- what needs a look: exit 1 -----------------------------------------------------------------
t  "a term a commit added and a later one removed: the commits scan finds it" 1 '✘ every commit \(message, identities, added lines\):' run 7
t  "…while the diff is clean"                           1 '✔ the diff'                                   run 7
t  "a term in the body"                                 1 '✘ the body:'                                  with ".body = \"about $other\"" 7
t  "…its line is shown under the label, not a scratch path" 1 '^      body:1:about ' with ".body = \"about $other\"" 7
tn "…so no scratch directory is named"                   1 'kit-audit-claims\.'                           with ".body = \"about $other\"" 7
t  "a term in the title"                                1 '✘ the title and the branch name:'             with ".title = \"$other again\"" 7
pr_json; rm -rf "$KIT_EVAL_STAMPS"
t  "no stamp for the changed suite"                     1 '✘ alpha: NO STAMP for the head'               clean 7
stamp
t  "the required check still running"                   1 '✘ Kit checks: IN_PROGRESS'                    with '.statusCheckRollup[0] |= (.status = "IN_PROGRESS" | .conclusion = "")' 7
t  "the required check failed"                          1 '✘ Kit checks: FAILURE'                        with '.statusCheckRollup[0].conclusion = "FAILURE"' 7
notrun='\(not required, but it did not run to a pass'
t  "a cancelled check that isn't required: not green"   1 "✘ Script tests \\(macOS\\): CANCELLED $notrun" with '.statusCheckRollup[1].conclusion = "CANCELLED"' 7
t  "a check that isn't required, still running: not green" 1 "✘ Script tests \\(macOS\\): IN_PROGRESS $notrun" with '.statusCheckRollup[1] |= (.status = "IN_PROGRESS" | .conclusion = "")' 7
t  "a check that isn't required and failed: not green"  1 "✘ Script tests \\(macOS\\): FAILURE $notrun" with '.statusCheckRollup[1].conclusion = "FAILURE"' 7
t  "a skip of any other check that isn't required: not green" 1 "✘ Script tests \\(macOS\\): SKIPPED $notrun" with '.statusCheckRollup[1].conclusion = "SKIPPED"' 7
t  "a pending status context that isn't required: not green" 1 "✘ legacy/status: PENDING $notrun" with '.statusCheckRollup[3].state = "PENDING"' 7
t  "the always-skipped job, cancelled: not green"       1 "✘ Release tags: CANCELLED $notrun" with '.statusCheckRollup[2].conclusion = "CANCELLED"' 7
again() { # <index of the check> <its start> <a second run's start> <a filter on the second run>
	echo ".statusCheckRollup[$1].startedAt = \"$2\" | .statusCheckRollup += [.statusCheckRollup[$1] | .startedAt = \"$3\" | $4]"
}
early=2026-01-02T01:00:00Z late=2026-01-02T02:00:00Z never=0001-01-01T00:00:00Z
cancelled='.conclusion = "CANCELLED"'
t  "run twice: an older cancelled run is not judged"    0 '· Script tests \(macOS\): SUCCESS \(not required\)$' with "$(again 1 "$late" "$early" "$cancelled")" 7
tn "run twice: …nor printed"                            0 'CANCELLED'                                     with "$(again 1 "$late" "$early" "$cancelled")" 7
t  "run twice: a newer cancelled run is judged"         1 "✘ Script tests \\(macOS\\): CANCELLED $notrun" with "$(again 1 "$early" "$late" "$cancelled")" 7
t  "run twice: a second run still queued is judged"     1 "✘ Script tests \\(macOS\\): QUEUED $notrun" with "$(again 1 "$late" "$early" '.status = "QUEUED" | .conclusion = ""')" 7
t  "run twice: a run with no start time is judged"      1 "✘ Script tests \\(macOS\\): CANCELLED $notrun" with "$(again 1 "$late" "$never" "$cancelled")" 7
t  "run twice: an older failure is judged"              1 "✘ Script tests \\(macOS\\): FAILURE $notrun" with "$(again 1 "$late" "$early" '.conclusion = "FAILURE"')" 7
t  "run twice: the required check, an older failure"    1 '✘ Kit checks: FAILURE'                        with "$(again 0 "$late" "$early" '.conclusion = "FAILURE"')" 7
t  "run twice: the required check, an older cancelled run" 1 '✘ Kit checks: CANCELLED'                   with "$(again 0 "$late" "$early" "$cancelled")" 7
t  "run twice: one name in two workflows, each judged"  1 "✘ Script tests \\(macOS\\): CANCELLED $notrun" with "$(again 1 "$late" "$early" "$cancelled | .workflowName = \"Other\"")" 7
t  "no run of the required check"                       1 '✘ Kit checks: no run on this commit'          with '.statusCheckRollup |= .[1:]' 7
t  "no checks at all"                                   1 '✘ Kit checks: no run on this commit'          with '.statusCheckRollup = null' 7
t  "a PR from a fork"                                   1 '✘ from a fork: its branch is not on origin'   with '.isCrossRepository = true' 7
t  "the PR moved since the stub was asked: it stops there" 1 '✘ the PR moved: gh says 0123456789abcdef0123456789abcdef01234567' with '.headRefOid = "0123456789abcdef0123456789abcdef01234567"' 7
tn "…before any other check"                            1 'Names|Evals|CI on'                            with '.headRefOid = "0123456789abcdef0123456789abcdef01234567"' 7

# --- which commits the body mentions -----------------------------------------------------------
# shellcheck disable=SC2016  # $named below is jq's variable, not the shell's
{
t  "with no review round on record here, the commit list says so" 0 "no review round on record in this clone for these commits .*the author's may be in another\): marked by what the body says" with '.body = "x"' 7
tn "…and no commit gets a word about a record"           0 'on record: '              with '.body = "x"' 7
# shellcheck disable=SC2016
t  "a commit named only on a drafted no-round line isn't a plain mention" 0 'change the skill \[NOT read by a round, the body says\]' with '.body = ("- no round: `" + $named + "` change the skill (touches: x)")' 7
t  "a commit inside a review range the body gives is marked as that" 0 'add a note \[in a range the body gives\]' with '.body = ("- round 1: high, `'"$(git -C "$kit" rev-parse --short=7 main)"'...'"$(git -C "$kit" rev-parse --short=7 feature/change~1)"'` (2026-01-02)")' 7
t  "…and so is a review range's last commit"            0 'drop the note \[in a range the body gives\]' with '.body = ("- round 1: high, `'"$(git -C "$kit" rev-parse --short=7 main)"'...'"$(git -C "$kit" rev-parse --short=7 feature/change~1)"'` (2026-01-02)")' 7
t  "…while a commit after that review range is not"     0 'change the skill \[NOT mentioned in the body\]' with '.body = ("- round 1: high, `'"$(git -C "$kit" rev-parse --short=7 main)"'...'"$(git -C "$kit" rev-parse --short=7 feature/change~1)"'` (2026-01-02)")' 7
t  "a commit before a review range's start isn't in it"  0 'add a note \[NOT mentioned in the body\]' with '.body = ("- round 2: high, `'"$(git -C "$kit" rev-parse --short=7 feature/change~1)"'...'"$(git -C "$kit" rev-parse --short=7 feature/change)"'` (2026-01-02)")' 7
t  "…nor is it mentioned by being that start"            0 'drop the note \[NOT mentioned in the body\]' with '.body = ("- round 2: high, `'"$(git -C "$kit" rev-parse --short=7 feature/change~1)"'...'"$(git -C "$kit" rev-parse --short=7 feature/change)"'` (2026-01-02)")' 7
t  "a review range whose ends aren't commits here marks nothing" 0 'add a note \[NOT mentioned in the body\]' with '.body = "round 1: `1111111...2222222`"' 7
t  "a no-round commit the body also explains in prose is still marked as that" 0 'change the skill \[NOT read by a round, the body says\]' with '.body = ("- no round: `" + $named + "` change the skill (touches: x)\n\nThe commit no round read: `" + $named + "` is the last round\u0027s fix.")' 7
t  "a commit another one's no-round line mentions isn't marked by it" 0 'change the skill \[NOT mentioned in the body\]' with '.body = ("- no round: `1234567` Revert " + $named + " (touches: x)")' 7
(cd "$kit" && scripts/review-stamp.sh --record high main...feature/change~1 >/dev/null)
t  "with the record in this clone, its rounds are shown"  0 '^      round 1: high [0-9a-f]+\.\.\.[0-9a-f]+ \(' with '.body = "x"' 7
t  "…each commit gets the round on record"               0 'add a note \[NOT mentioned in the body; on record: round 1\]' with '.body = "x"' 7
t  "…or that none read it, beside what the body says"    0 'change the skill \[mentioned in the body; on record: no round\]' with '.body = ("round 9 read " + $named)' 7
(cd "$kit" && scripts/review-stamp.sh --record low main...feature/change~1 >/dev/null; scripts/review-stamp.sh --record high feature/change~1...feature/change >/dev/null)
sed "s/^main\\([[:space:]]\\)/feature\\/change\\1/" "$KIT_REVIEW_STAMPS/rounds" >"$T/own"; cat "$T/own" >"$KIT_REVIEW_STAMPS/rounds"
t  "…numbered as the author's own list has them, a second read of the same commits included" 0 'change the skill \[.*; on record: round 3\]' with '.body = "x"' 7
mv "$KIT_REVIEW_STAMPS/rounds" "$T/rounds.away"; mkdir "$KIT_REVIEW_STAMPS/rounds"
t  "a record of rounds that can't be read needs a look"  1 "✘ the record of review rounds couldn't be read: .*can't read" with '.body = "x"' 7
rm -rf "$KIT_REVIEW_STAMPS"
mv "$kit/scripts/review-stamp.sh" "$T/rs.away"
t  "without review-stamp.sh the commit list says it has no record to read" 0 'no scripts/review-stamp\.sh beside this script' with '.body = "x"' 7
mv "$T/rs.away" "$kit/scripts/review-stamp.sh"
t  "a hash inside a longer run of hex isn't a mention"  0 'change the skill \[NOT mentioned in the body\]' with '.body = ("run 99" + $named + "55 ok")' 7
t  "nor is one in an earlier audit's report"            0 'change the skill \[NOT mentioned in the body\]' with '.body = ("## Test plan\nfine\n\n## Audit report: b at " + $named + "\nfixed\n")' 7
t  "…while one after that report's part is"             0 'change the skill \[mentioned in the body\]'  with '.body = ("## Audit report: b\nfixed\n\n## Later\nsee " + $named + "\n")' 7
}

# --- what a fix would cost ---------------------------------------------------------------------
pr_json
t  "a plugin file costs its suite, by its case count"   0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins/alpha/skills/a/SKILL\.md' clean 7 --touch plugins/alpha/skills/a/SKILL.md
t  "…and a skill file may cost cross-plugin too"        0 'description line, cross-plugin too: about [$]0\.50 \(2 cases\)' clean 7 --touch plugins/alpha/skills/a/SKILL.md
t  "a changelog and a manifest cost nothing"            0 'no eval run: plugins/alpha/CHANGELOG\.md, plugins/alpha/\.claude-plugin/plugin\.json' clean 7 --touch plugins/alpha/CHANGELOG.md plugins/alpha/.claude-plugin/plugin.json
t  "…and then no suite loses its stamp"                 0 'no suite loses its stamp'                     clean 7 --touch plugins/alpha/CHANGELOG.md scripts/x.sh
t  "a plugin with no suite costs nothing"               0 'no eval run: plugins/beta/skills/b/SKILL\.md' clean 7 --touch plugins/beta/skills/b/SKILL.md
t  "a root eval file costs the cross-plugin suite"      0 '[$] cross-plugin: about [$]0\.50 \(2 cases\): evals/x-case/prompt\.md' clean 7 --touch ./evals/x-case/prompt.md
t  "two files of one plugin are one run"                0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins/alpha/skills/a/SKILL\.md, plugins/alpha/evals/one-case/prompt\.md' clean 7 --touch plugins/alpha/skills/a/SKILL.md plugins/alpha/evals/one-case/prompt.md
t  "an absolute path inside the repo is read the same"  0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins/alpha/skills/a/SKILL\.md' clean 7 --touch "$kit/plugins/alpha/skills/a/SKILL.md"
t  "a plugin's directory costs its suite"               0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins/alpha$' clean 7 --touch plugins/alpha/
t  "a changelog deeper in a plugin isn't the free one"  0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins/alpha/skills/a/CHANGELOG\.md' clean 7 --touch plugins/alpha/skills/a/CHANGELOG.md
t  "a relative path with a doubled slash costs its suite" 0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins/alpha/skills/a/SKILL\.md$' clean 7 --touch plugins//alpha/skills/a/SKILL.md
t  "…and so does one with a '.' segment"               0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins/alpha/skills/a/SKILL\.md$' clean 7 --touch plugins/./alpha/skills/a/./SKILL.md
t  "…and a doubled slash before skills/ still warns of cross-plugin" 0 'description line, cross-plugin too' clean 7 --touch plugins/alpha//skills/a/SKILL.md
t  "a path at neither the head nor the checkout is flagged" 0 '⚠ not at the head or in this checkout.*: plugin/alpha/skills/a/SKILL\.md$' clean 7 --touch plugin/alpha/skills/a/SKILL.md
t  "…a new file in a plugin still costs its suite"      0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins/alpha/evals/new-case/prompt\.md' clean 7 --touch plugins/alpha/evals/new-case/prompt.md
tn "…and a path that exists isn't flagged"              0 'not at the head'                              clean 7 --touch plugins/alpha/skills/a/SKILL.md
t  "an absolute path with a doubled slash and a '.' segment" 0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins/alpha/skills/a/SKILL\.md$' clean 7 --touch "$kit//plugins/./alpha/skills/a/SKILL.md"
t  "plugins itself costs every plugin's suite"          0 '[$] alpha: about [$]0\.25 \(1 cases\): plugins$' clean 7 --touch plugins
tn "…but not cross-plugin's, unless a description changes" 0 '[$] cross-plugin'                        clean 7 --touch plugins
t  "the repo root costs every suite"                    0 '[$] cross-plugin: about [$]0\.50 \(2 cases\): \.$' clean 7 --touch .
t  "…written ./ too"                                    0 '[$] alpha: about [$]0\.25 \(1 cases\): \.$'   clean 7 --touch ./
t  "…or as the repo's absolute path"                    0 '[$] alpha: about [$]0\.25 \(1 cases\): \.$'   clean 7 --touch "$kit"
t  "lib/eval-stamp.sh: every suite, if the ids change"  0 'eval_content_id hashes, every stamp stops matching: about [$]0\.75 \(3 cases\)' clean 7 --touch scripts/lib/eval-stamp.sh
t  "…and so does a directory that holds it"             0 'eval_content_id hashes, every stamp stops matching' clean 7 --touch scripts/lib/
tn "…and no such line without it"                       0 'eval_content_id'                             clean 7 --touch scripts/x.sh
t  "package.json: every suite, if the pin changes"    0 'changes the pinned CLI, every suite: about [$]0\.75 \(3 cases\)' clean 7 --touch package.json
tn "…and no such line without it"                       0 'pinned CLI'                                   clean 7 --touch scripts/x.sh
tn "without --touch, no cost section"                   0 'A fix that edits'                             clean 7

# --- when it can't run: exit 2 -----------------------------------------------------------------
t  "no PR number"                                       2 'usage: audit-claims.sh <pr number>'           run
t  "a PR that isn't a number"                           2 'usage: audit-claims.sh <pr number>'           run seven
t  "--touch with no path"                               2 '--touch needs at least one path'              run 7 --touch
t  "a --touch path outside the repo"                    2 '--touch: /somewhere/else\.md is outside this repo' run 7 --touch /somewhere/else.md
t  "a --touch path with .. in it"                       2 "give paths from the repo root, without '\.\.': \.\./kit/plugins/alpha/x" run 7 --touch ../kit/plugins/alpha/x
t  "…the message names the path as it was given"       2 "without '\\.\\.': plugins//\\.\\./x$"     run 7 --touch plugins//../x
t  "an unknown option"                                  2 'unknown option: --fix'                        run --fix 7
missing_gh() { KIT_AUDIT_GH=$T/not-there run 7; }
t  "no gh to run"                                       2 'gh is needed \(.*/not-there not found\)'     missing_gh
tn "…and it stops there, before trying to run it"       2 'pr view 7 failed'                             missing_gh
no_gh() { STUB_GH_RC=1 run 7; }
t  "the stub fails: its message is shown"               2 'pr view 7 failed: stub: no such pull request' no_gh
t  "a PR with no pull ref on the remote"                2 'git fetch origin pull/8/head failed'          clean 8
no_terms() { FORBIDDEN_TERMS_FILE=$T/none run 7; }
t  "no terms file: the scan can't run, and that isn't a pass" 2 'the names scan could not run on the diff' no_terms
no_repo() { env -u KIT_AUDIT_REPO "$claims" 7; }
t  "a remote that isn't GitHub, and no KIT_AUDIT_REPO"  2 'cannot read <owner/name> from origin'         no_repo
# A GitHub URL: the name is read from it before the fetch, which the file-only
# protocol list then refuses, so nothing reaches the network.
hub_remote() {
	git -C "$kit" remote add hub "https://github.com/acme/other-kit.git"
	env -u KIT_AUDIT_REPO KIT_AUDIT_REMOTE=hub GIT_ALLOW_PROTOCOL=file "$claims" 7 2>&1 | tail -1
	echo "exit ${PIPESTATUS[0]}"
	git -C "$kit" remote remove hub
	cat "$STUB_GH_ARGS"
}
t  "a GitHub remote: <owner/name> is read from its URL"  0 '^pr view 7 --repo acme/other-kit --json '     hub_remote
t  "…and the fetch that fails is said"                  0 'git fetch hub failed'                         hub_remote
t  "…with exit 2"                                       0 '^exit 2$'                                     hub_remote

done_testing
