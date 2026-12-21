#!/usr/bin/env bash
# Cases for scripts/hooks/pre-push and scripts/install-hooks.sh: real `git push`es from
# a throwaway clone to a throwaway remote. The clone's scripts/check.sh is a stub that
# fails when the files it lists, the way the real one does (`git ls-files -co
# --exclude-standard`), include one named check-must-fail*, so these cases
# cover the hook's own work: which commits it scans, what it scans in them, and which
# commit it runs check.sh on.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
g() { git -c user.name=t -c user.email=t@example.invalid "$@"; }

printf 'acme-shop  # a made-up consuming repo\n' >"$T/terms"
export FORBIDDEN_TERMS_FILE=$T/terms

remote=$T/remote.git
git init -q --bare "$remote"
repo=$T/repo
git init -q -b main "$repo"
cd "$repo" || exit 2
mkdir -p scripts/hooks scripts/lib
cp "$KIT/scripts/hooks/pre-push" scripts/hooks/
cp "$KIT/scripts/lib/eval-stamp.sh" scripts/lib/
export KIT_EVAL_STAMPS=$T/stamps   # never the real clone's stamps
export KIT_REVIEW_STAMPS=$T/review-stamps   # nor its review rounds
cp "$KIT/scripts/scan-terms.sh" "$KIT/scripts/install-hooks.sh" "$KIT/scripts/review-stamp.sh" scripts/
cat >scripts/check.sh <<'STUB'
#!/usr/bin/env bash
if git ls-files -co --exclude-standard | grep -q '^check-must-fail'; then echo "stub check: failing on purpose"; exit 1; fi
echo "stub check: ok"
STUB
chmod +x scripts/check.sh scripts/hooks/pre-push scripts/*.sh
echo "hello" >README.md
printf '*.ign\n' >.gitignore
g add -A && g commit -qm "start"
git remote add origin "$remote"

t "install-hooks.sh sets core.hooksPath for the clone" 0 'hooks installed' scripts/install-hooks.sh
t "…to a directory in the shared git dir"              0 '/kit-hooks$'     git config core.hooksPath
first_push() { git push origin main >"$T/first.log" 2>&1; local rc=$?; cat "$T/first.log"; return $rc; }
t "the first push of a clean commit passes"            0 'pre-push: 1 commit\(s\) scanned, check\.sh passed on 1 tip' first_push
t "…and says the whole history was scanned as new"    0 'no tracking refs for origin yet, so every commit sent to it is scanned as new' cat "$T/first.log"

# commit <message> <file> <content>: one commit on the current branch.
commit() { printf '%s\n' "$3" >"$2"; g add -A; g commit -qm "$1"; }
# Each rejected case is undone afterwards, so the next one starts from the remote's tip.
undo() { git reset -q --hard origin/main; git clean -fdq; }

# --- what is scanned in a pushed commit --------------------------------------------------
commit "add notes" notes.md "we met the acme-shop team"
t "a term in an added line is refused"          1 'commit [0-9a-f]{12}:.*acme-shop' git push origin main
t "…and says how to fix it"                     1 'Amend or rebase'                 git push origin main
undo
commit "fix for acme-shop" notes.md "nothing here"
t "a term in a commit message is refused"       1 'commit [0-9a-f]{12}:.*fix for acme-shop' git push origin main
undo
commit "add a file" acme-shop.md "nothing here"
t "a term in a file name is refused"            1 'commit [0-9a-f]{12}:.*acme-shop\.md' git push origin main
undo
commit "rename target" plain.md "nothing here"; git push -q origin main >/dev/null 2>&1
git mv plain.md acme-shop-notes.md; g commit -qm "rename"
t "a rename to a name with a term is refused"   1 'acme-shop-notes\.md' git push origin main
undo
printf 'bin\0ary acme-shop\n' >blob.dat; g add -A; g commit -qm "a binary file"
t "a term in a file git calls binary is refused" 1 'commit [0-9a-f]{12}:.*acme-shop' git push origin main
undo
commit "add it" notes.md "acme-shop"; commit "take it out again" notes.md "clean now"
t "added in one commit, removed in the next: still refused" 1 'commit [0-9a-f]{12}:' git push origin main
undo

# A commit that only REMOVES a term the remote already has can be pushed (that is the fix).
commit "leak" leak.md "acme-shop"
FORBIDDEN_TERMS_FILE=$T/other-terms sh -c 'printf "unrelated-term\n" >"$FORBIDDEN_TERMS_FILE"; git push -q origin main >/dev/null 2>&1'
commit "remove the leak" leak.md "gone"
t "a commit that removes a term can be pushed"  0 'commit\(s\) scanned' git push origin main

# The author and committer are published with the commit.
printf 'x\n' >by.md; g add -A; GIT_AUTHOR_EMAIL=jane@acme-shop.example g commit -qm "an author"
t "a term in the author's email is refused"     1 'commit [0-9a-f]{12}:.*jane@acme-shop' git push origin main
undo
printf 'x\n' >by.md; g add -A; GIT_COMMITTER_NAME="acme-shop bot" g commit -qm "a committer"
t "a term in the committer's name is refused"   1 'commit [0-9a-f]{12}:.*acme-shop bot' git push origin main
undo

# A commit another remote already has is still new to this one: pushed first to a mirror
# (skipping the hook, as a push from another clone would), then here. The term is only in
# the message, where check.sh can't see it.
git init -q --bare "$T/mirror.git"; git remote add mirror "$T/mirror.git"
printf 'y\n' >mirrored.md; g add -A; g commit -qm "fix for acme-shop"
git push -q --no-verify mirror main >/dev/null 2>&1
t "a commit only another remote has is still scanned" 1 'commit [0-9a-f]{12}:.*fix for acme-shop' git push origin main
undo

# A push to a URL. The history holds a commit that added a term and a later one that
# removed it (above), both on origin: a scan from the root refuses the push, so a push
# that goes through was scanned against origin's refs.
# by_url [<url>]: push HEAD to a new branch by URL, then take the branch away again, so
# every call starts from the same remote.
by_url() {
	local rc
	git push "${1:-$remote}" HEAD:refs/heads/by-url 2>&1; rc=$?
	git push -q --no-verify origin --delete by-url >/dev/null 2>&1
	return $rc
}
commit "a clean one" clean.md "fine"
t  "a push to a configured remote's URL scans what that remote lacks" 0 'pre-push: 1 commit\(s\) scanned' by_url
tn "…as that remote's, with no word about an unknown URL" 0 'no remote is configured' by_url
undo
# The commit only the mirror has (above): new to origin, by name or by URL.
git reset -q --hard mirror/main
t  "…and a commit only another remote has is still scanned there" 1 'commit [0-9a-f]{12}:.*fix for acme-shop' by_url
# The same remote stored through an insteadOf alias: git hands the hook the rewritten
# URL, which the stored one doesn't equal as written.
git config "url.$T/.insteadOf" "al:"
git remote set-url origin al:remote.git
t  "a remote stored through an insteadOf alias is matched to a push by its full URL" 1 'commit [0-9a-f]{12}:.*fix for acme-shop' by_url
tn "…not taken for a URL no remote has"         1 'no remote is configured' by_url
git remote set-url origin "$remote"
t  "…and a push typed as the alias is matched to a remote stored in full" 1 'commit [0-9a-f]{12}:.*fix for acme-shop' by_url al:remote.git
git config --unset "url.$T/.insteadOf"
# A fork's upstream: named in kit.publishedRemotes, its commits count as published.
git config --add kit.publishedRemotes mirror
t  "kit.publishedRemotes: that remote's commits aren't scanned again, and the push says so" 0 'skipping commits mirror already has too \(kit\.publishedRemotes\)' by_url
git config --unset-all kit.publishedRemotes; git config --add kit.publishedRemotes nope
t  "…a name that isn't a remote is said, and ignored" 1 "kit\.publishedRemotes names nope, which isn.t a remote here; ignored" by_url
git config --unset-all kit.publishedRemotes
undo
git init -q --bare "$T/elsewhere.git"
to_elsewhere() { git push "$T/elsewhere.git" HEAD:refs/heads/main; }
t  "a push to a URL no remote has is scanned from the root, whatever other remotes have" 1 'commit [0-9a-f]{12}:.*acme-shop' to_elsewhere
t  "…and the hook says why, and what to do if it has the history" 1 'no remote is configured for .*elsewhere\.git, so every commit sent there is scanned as new\. If it already has this history, add it first: git remote add <name> .*elsewhere\.git && git fetch <name>' to_elsewhere
# The commit only the mirror has (above): its term is only in the message, so check.sh can't see it.
git reset -q --hard mirror/main
t  "…a commit only a private mirror has included"  1 'commit [0-9a-f]{12}:.*fix for acme-shop' to_elsewhere
undo
git config --add kit.publishedRemotes origin
t  "…and kit.publishedRemotes still counts there"   0 'skipping commits origin already has too' to_elsewhere
git config --unset-all kit.publishedRemotes
# A named remote just added, with no tracking refs: everything is new to it, the term
# added and removed above included, and no other remote's refs stand in for its own.
git remote add fresh "$T/elsewhere.git"
t  "a first push to a named remote with no tracking refs is scanned from the root" 1 'commit [0-9a-f]{12}:.*acme-shop' git push fresh HEAD:refs/heads/other
t  "…and the hook says why, and what to do if the remote has the history" 1 'no tracking refs for fresh yet, so every commit sent to it is scanned as new\. If it already has this history, run: git fetch fresh' git push fresh HEAD:refs/heads/other
git fetch -q fresh
t  "…after a fetch, only what that remote lacks is scanned" 0 'pre-push: 0 commit\(s\) scanned' git push fresh HEAD:refs/heads/other
git remote remove fresh

# --- refs -----------------------------------------------------------------------------------
git switch -q -c feature/acme-shop-fix
t "a term in a branch name is refused"          1 'ref name refs/heads/feature/acme-shop-fix' git push origin feature/acme-shop-fix
git switch -q main; git branch -q -D feature/acme-shop-fix
g tag -a v9 -m "release for acme-shop"
t "a term in an annotated tag's message is refused" 1 'tag refs/tags/v9:.*acme-shop' git push origin v9
git tag -d v9 >/dev/null
g tag -a v9 -m "a clean release"
t "a clean annotated tag passes"                0 'pre-push:'           git push origin v9
git switch -q -c side
t "a new branch at a commit the remote has scans nothing" 0 'pre-push: 0 commit\(s\) scanned' git push origin side
t "deleting a remote branch is allowed"         0 ''                    git push origin --delete side
git switch -q main; git branch -q -D side

# --- check.sh runs on the pushed commit, not the working tree --------------------------------
commit "ok" ok.md "fine"; touch check-must-fail
t "an untracked file can't fail the check"      0 'check\.sh passed on 1 tip' git push origin main
rm -f check-must-fail
commit "break the check" check-must-fail "x"; rm -f check-must-fail
t "a commit that fails check.sh is refused, even with the working tree fixed" 1 'check\.sh failed on [0-9a-f]{12}' git push origin main
t "…and the check's own output is shown"        1 'stub check: failing on purpose' git push origin main
undo

# --- when the scan can't run -------------------------------------------------------------------
commit "one more" more.md "fine"
no_terms() { FORBIDDEN_TERMS_FILE=$T/nope git push origin main; }
t "no terms file: refused, not skipped"         1 'refusing to push unscanned content' no_terms
t "with the file back, the same push passes"    0 'pre-push:'           git push origin main

# --- evals: a warning when a suite changed and no passing run is on record --------------------------
# One push per state, kept in a file: a second push of the same commit has nothing new.
pushed() { cat "$T/push.log"; }
push_main() { git push origin main >"$T/push.log" 2>&1; echo "push exit $?" >>"$T/push.log"; }
warned='no passing eval run on record'
mkdir -p plugins/p1/.claude-plugin plugins/p1/skills/s plugins/p1/evals/one plugins/bare/skills/b evals/pair
echo '{"name": "p1", "version": "1.0.0"}' >plugins/p1/.claude-plugin/plugin.json
printf '## 1.0.0\n\n- First.\n' >plugins/p1/CHANGELOG.md
printf -- '---\nname: s\ndescription: Does a thing. Use when asked.\n---\n\nBody.\n' >plugins/p1/skills/s/SKILL.md
echo "A request." >plugins/p1/evals/one/prompt.md
echo "no suite here" >plugins/bare/skills/b/SKILL.md
echo "A request." >evals/pair/prompt.md
g add -A; g commit -qm "a plugin with a suite, and a cross-plugin suite"; push_main
t  "a pushed suite with no run on record: a warning naming each" 0 "$warned for what this branch changes in: p1 cross-plugin\$" pushed
t  "…with each suite's own command"               0 '^    scripts/run-evals\.sh cross-plugin$' pushed
t  "…a plugin's suite too"                         0 '^    scripts/run-evals\.sh p1$' pushed
t  "…to run from a checkout of the pushed branch"  0 'from a checkout of the pushed branch with nothing uncommitted \(each command reads the checkout it runs in\), run each:$' pushed
t  "…or the one that runs them all"               0 '^  or all of them in turn:$' pushed
t  "…which is --unstamped"                        0 '^    scripts/run-evals\.sh --unstamped$' pushed
t  "…and the push goes ahead"                     0 '^push exit 0$'     pushed
tn "…a plugin with no suite isn't named"          0 'bare'              pushed
echo '{"name": "p1", "version": "1.0.1"}' >plugins/p1/.claude-plugin/plugin.json
printf '## 1.0.1\n\n- Second.\n' >plugins/p1/CHANGELOG.md
g add -A; g commit -qm "only the version and the changelog"; push_main
tn "a change to only the changelog and plugin.json isn't warned about" 0 "$warned" pushed
commit "a skill's body" plugins/p1/skills/s/extra.md "more"; push_main
t  "a change inside the plugin warns for that plugin only" 0 "$warned for what this branch changes in: p1\$" pushed
# A stamp for the content about to be pushed, as run-evals.sh writes it.
# shellcheck source=scripts/lib/eval-stamp.sh
. scripts/lib/eval-stamp.sh
printf 'x\n' >>plugins/p1/skills/s/extra.md; g add -A; g commit -qm "a stamped change"
mkdir -p "$KIT_EVAL_STAMPS"
printf '%s 2026-01-01 model=sonnet runs=3 claude=9.9.9\n' "$(eval_content_id HEAD p1)" >>"$KIT_EVAL_STAMPS/p1"
push_main
tn "a suite with a passing run on record for that content isn't warned about" 0 "$warned" pushed
t  "…and the push still reports its scan"         0 'pre-push: 1 commit\(s\) scanned' pushed
printf -- '---\nname: s\ndescription: Does another thing. Use when asked.\n---\n\nBody.\n' >plugins/p1/skills/s/SKILL.md
g add -A; g commit -qm "a description"; push_main
t  "a changed description warns for the cross-plugin suite too" 0 "$warned for what this branch changes in: p1 cross-plugin\$" pushed
# A feature branch: the reminder stays until a run is on record, on every push, not
# only on the push that brought the change.
git switch -q -c feature
commit "a feature's skill change" plugins/p1/skills/s/extra.md "feature"
git push origin feature >"$T/push.log" 2>&1
t  "a branch that changes a suite is warned about" 0 "$warned for what this branch changes in: p1\$" pushed
commit "docs only" docs.md "notes"
git push origin feature >"$T/push.log" 2>&1
t  "…and again on a later push that doesn't touch it, while no run is on record" 0 "$warned for what this branch changes in: p1\$" pushed
git push origin HEAD:refs/heads/feature-again >"$T/push.log" 2>&1
tn "…but not for a push that sends no commit (a second name for the same tip)" 0 "$warned" pushed
printf '%s 2026-01-01 model=sonnet runs=3 claude=9.9.9\n' "$(eval_content_id HEAD p1)" >>"$KIT_EVAL_STAMPS/p1"
commit "more docs" docs.md "more notes"
git push origin feature >"$T/push.log" 2>&1
tn "…until the run is made"                       0 "$warned" pushed
git switch -q main; git branch -q -D feature
git switch -q -c same-commit
git push origin same-commit >"$T/push.log" 2>&1
tn "a new branch at a commit the remote has isn't warned about again" 0 "$warned" pushed
git switch -q main; git branch -q -D same-commit
# A branch that changes no suite but merges published work that did: nothing to run.
git switch -q -c merges-main origin/main~1
commit "elsewhere" elsewhere.md "x"; g merge -q --no-edit origin/main
git push origin merges-main >"$T/push.log" 2>&1
tn "a branch that only merges published plugin changes isn't warned about" 0 "$warned" pushed
t  "…though its own commits are scanned"          0 'pre-push: 2 commit\(s\) scanned' pushed
git switch -q main; git branch -q -D merges-main
# A push scanned from the root (a URL no remote has) has nothing under it: the reminder
# compares with origin's default branch, or it would name every suite. The old
# commits' term is left out of the scan here, so the push gets as far as the reminder.
git switch -q -c by-url-docs
commit "docs for elsewhere" docs.md "elsewhere's notes"
git init -q --bare "$T/unknown.git"
printf 'unrelated-term\n' >"$T/other-terms"
to_unknown() { FORBIDDEN_TERMS_FILE=$T/other-terms git push "$T/unknown.git" "HEAD:refs/heads/$1" >"$T/push.log" 2>&1; echo "push exit $?" >>"$T/push.log"; }
to_unknown docs
t  "a push to a URL no remote has goes through when nothing in the history has a term" 0 '^push exit 0$' pushed
tn "…and isn't warned about suites the branch didn't change" 0 "$warned" pushed
commit "a skill change for elsewhere" plugins/p1/skills/s/extra.md "for elsewhere"
to_unknown skill
t  "…but is about one it did"                      0 "$warned for what this branch changes in: p1\$" pushed
commit "more docs for elsewhere" docs.md "more"
to_unknown skill
t  "…again on a later push there, while no run is on record" 0 "$warned for what this branch changes in: p1\$" pushed
git push -q --no-verify mirror +HEAD:refs/heads/main 2>/dev/null
to_unknown mirrored
t  "…and when another remote's main already has the branch" 0 "$warned for what this branch changes in: p1\$" pushed
git remote add newcomer "$T/unknown.git"
FORBIDDEN_TERMS_FILE=$T/other-terms git push newcomer HEAD:refs/heads/named >"$T/push.log" 2>&1
t  "a named remote never fetched is compared with origin's too" 0 "$warned for what this branch changes in: p1\$" pushed
git remote remove newcomer
git switch -q main; git branch -q -D by-url-docs
mv scripts/lib/eval-stamp.sh "$T/eval-stamp.away"
commit "another change" plugins/p1/skills/s/extra.md "again"; push_main
t  "without the stamp helper the hook says it can't check" 0 "can.t check for eval runs \(scripts/lib/eval-stamp\.sh is missing" pushed
t  "…and the push goes ahead"                     0 '^push exit 0$'     pushed
mv "$T/eval-stamp.away" scripts/lib/eval-stamp.sh

# --- every worktree, and checkouts without the hook ---------------------------------------------
git worktree add -q "$T/linked" -b linked-branch
in_linked() { (cd "$T/linked" && "$@"); }
(cd "$T/linked" && printf 'acme-shop\n' >w.md && g add -A && g commit -qm "from the worktree")
t "a linked worktree is covered too"            1 'commit [0-9a-f]{12}:.*acme-shop' in_linked git push origin linked-branch
# A push from a linked worktree: git sets GIT_DIR for the hook, and check.sh must still
# list the pushed commit's files, not the pushing worktree's index. A file force-added
# past .gitignore, committed, then dropped from the index is in the commit only.
git worktree add -q "$T/linked2" -b ignored-branch origin/main
in_linked2() { (cd "$T/linked2" && "$@"); }
(cd "$T/linked2" && printf 'x\n' >check-must-fail.ign && g add -f check-must-fail.ign \
	&& g commit -qm "a force-added file" && git rm -q --cached check-must-fail.ign)
t "from a linked worktree, check.sh sees the pushed commit's files" 1 'check\.sh failed on [0-9a-f]{12}' in_linked2 git push origin ignored-branch

# --- review rounds: a warning for a commit under scripts/, plugins/, or .claude/ no round read ------
# On a branch of its own: its base stays where it left main, so the reminder repeats.
git switch -q main; git switch -q -c topic
push_topic() { git push origin topic >"$T/push.log" 2>&1; echo "push exit $?" >>"$T/push.log"; }
unread_warn='no review round on record for these commits under scripts/, plugins/, or \.claude/:$'
before=$(git rev-parse HEAD)
commit "a script change nobody reviewed" scripts/extra.sh "echo hi"; push_topic
t  "review: a pushed script commit with no round is named" 0 '^    [0-9a-f]+ a script change nobody reviewed$' pushed
t  "review: …under the warning's own line"         0 "$unread_warn"      pushed
t  "review: …with the command that records a round" 0 'scripts/review-stamp\.sh --record <level> <range>' pushed
t  "review: …and the push goes ahead"              0 '^push exit 0$'     pushed
commit "a readme line" README.md "more words"; push_topic
tn "review: a commit outside the three directories isn't named" 0 'a readme line' pushed
t  "review: …while the earlier one still is, on the next push" 0 '^    [0-9a-f]+ a script change nobody reviewed$' pushed
scripts/review-stamp.sh --record high "$before...HEAD" >/dev/null
commit "another readme line" README.md "and more"; push_topic
tn "review: a commit in a recorded round is no longer named" 0 'a script change nobody reviewed' pushed
tn "review: …and with none left there's no warning" 0 'no review round on record' pushed
chmod -x scripts/review-stamp.sh
commit "a skill change" plugins/p1/skills/s/extra2.md "x"; push_topic
t  "review: without the script the hook says it can't check" 0 "can.t check for review rounds \(scripts/review-stamp\.sh is missing" pushed
t  "review: …and that push goes ahead too"         0 '^push exit 0$'     pushed
chmod +x scripts/review-stamp.sh
mv "$KIT_REVIEW_STAMPS" "$T/review-stamps.away"; mkdir -p "$KIT_REVIEW_STAMPS/rounds"
commit "one more skill change" plugins/p1/skills/s/extra3.md "x"; push_topic
t  "review: a record it can't read is said, not taken as no rounds" 0 "can.t check for review rounds \(scripts/review-stamp\.sh --unread failed" pushed
rm -rf "$KIT_REVIEW_STAMPS"; mv "$T/review-stamps.away" "$KIT_REVIEW_STAMPS"
mv scripts/lib/eval-stamp.sh "$T/eval-stamp.away"
commit "a change with no helper" plugins/p1/skills/s/extra4.md "x"; push_topic
t  "review: without the helper that finds the base the hook says it can't check" 0 "can.t check for review rounds \(scripts/lib/eval-stamp\.sh, which finds" pushed
mv "$T/eval-stamp.away" scripts/lib/eval-stamp.sh
commit "the helper is back" README.md "back"; git switch -q -c topic-too; commit "one more on top" scripts/extra5.sh "x"; git switch -q topic; commit "and one here" scripts/extra6.sh "x"
git push origin topic topic-too >"$T/push.log" 2>&1
once() { grep -c 'one more skill change$' "$T/push.log"; }
t  "review: a commit on two pushed branches is named once" 0 '^1$'               once
git init -q --bare "$T/nobase.git"; git init -q -b main "$T/nobase"
in_nobase() { (cd "$T/nobase" && "$@"); }
mkdir -p "$T/nobase/scripts"; cp -R scripts/hooks scripts/lib scripts/check.sh scripts/scan-terms.sh scripts/review-stamp.sh "$T/nobase/scripts/"
in_nobase git add -A; in_nobase git -c user.name=t -c user.email=t@example.invalid commit -qm "start"
in_nobase git remote add origin "$T/nobase.git"; in_nobase git config core.hooksPath "$T/nobase/scripts/hooks"
t  "review: with no default branch to compare with the hook says it can't check" 0 "can.t check for review rounds \(no default branch of origin" in_nobase git push origin main

git switch -q -c before-the-hook
git rm -q scripts/hooks/pre-push; g commit -qm "a branch without the hook script"
t "a checkout without the hook script refuses to push" 1 'is missing in this checkout' git push origin before-the-hook

done_testing
