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
mkdir -p scripts/hooks
cp "$KIT/scripts/hooks/pre-push" scripts/hooks/
cp "$KIT/scripts/scan-terms.sh" "$KIT/scripts/install-hooks.sh" scripts/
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
t "the first push of a clean commit passes"            0 'pre-push: 1 commit\(s\) scanned, check\.sh passed on 1 tip' git push origin main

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
# removed it (above), both on origin: scanning from the root would refuse every push.
t "a push to a configured remote's URL uses that remote's refs" 0 'pre-push: 0 commit\(s\) scanned' git push "$remote" HEAD:refs/heads/by-url
git push -q origin --delete by-url >/dev/null 2>&1
git init -q --bare "$T/elsewhere.git"
t "a push to a URL no remote has skips what any remote has, and says so" 0 'no remote is configured for .*elsewhere\.git' git push "$T/elsewhere.git" HEAD:refs/heads/main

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
git switch -q -c before-the-hook
git rm -q scripts/hooks/pre-push; g commit -qm "a branch without the hook script"
t "a checkout without the hook script refuses to push" 1 'is missing in this checkout' git push origin before-the-hook

done_testing
