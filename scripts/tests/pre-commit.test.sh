#!/usr/bin/env bash
# Cases for scripts/hooks/pre-commit and the stub scripts/install-hooks.sh installs for
# it: real `git commit`s in a throwaway clone whose scripts/check.sh is a stub that
# records its arguments and fails when a file named check-must-fail* is there. What
# `check.sh --fast` itself leaves out is in check.test.sh.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
g() { git -c user.name=t -c user.email=t@example.invalid "$@"; }
printf 'acme-shop  # a made-up consuming repo\n' >"$T/terms"
export FORBIDDEN_TERMS_FILE=$T/terms STUB_LOG=$T/check.log

repo=$T/repo
git init -q -b main "$repo"
cd "$repo" || exit 2
mkdir -p scripts/hooks
cp "$KIT/scripts/hooks/pre-commit" "$KIT/scripts/hooks/pre-push" scripts/hooks/ || exit 2
cp "$KIT/scripts/scan-terms.sh" "$KIT/scripts/install-hooks.sh" scripts/ || exit 2
cat >scripts/check.sh <<'STUB'
#!/usr/bin/env bash
echo "$(pwd -P): args=[$*] CI=[${CI:-}]" >>"$STUB_LOG"
echo "⚠ stub check: a warning"
if git ls-files -co --exclude-standard | grep -q '^check-must-fail'; then echo "✘ stub check: failing on purpose"; exit 1; fi
echo "✔ stub check: ok"
STUB
chmod +x scripts/check.sh scripts/*.sh scripts/hooks/*
echo hello >README.md
g add -A && g commit -qm start || exit 2
here=$(pwd -P)
checks() { cat "$STUB_LOG" 2>/dev/null || echo "check.sh never ran"; }
# commit <message> <file>: one new file, committed; the hook's output and git's exit code.
commit() { echo x >"$2"; g add -A; g commit -qm "$1" 2>&1; }
subject() { git log -1 --format=%s; }

: >"$STUB_LOG"
t  "before install-hooks.sh, a commit runs no check" 0 ''                 commit "unchecked" a.md
t  "…none at all"                                   0 '^$'                checks
no_terms() { FORBIDDEN_TERMS_FILE=$T/none scripts/install-hooks.sh; }
t  "with no terms file, the installer says commits are refused too" 0 '^⚠ no \.forbidden-terms yet: create it in the main clone, or every commit and push will be refused' no_terms
t  "install-hooks.sh names both hooks"              0 '^✔ hooks installed \(pre-commit, pre-push\): core\.hooksPath = .*/kit-hooks$' scripts/install-hooks.sh
t  "…and puts a stub for each in the shared git dir" 0 '^pre-commit pre-push $' sh -c "ls '$(git rev-parse --path-format=absolute --git-common-dir)/kit-hooks' | tr '\n' ' '"
t  "a commit now runs the fast check, and says so"  0 '^✔ pre-commit: scripts/check\.sh --fast passed \(the script tests run at the push\)$' commit "checked" b.md
t  "…check.sh got --fast, from the checkout's root" 0 "^$here: args=\\[--fast\\] " checks
t  "…the check's warnings are shown"                0 '^⚠ stub check: a warning$' commit "warned" c.md
tn "…but not its other lines"                       0 'stub check: ok'    commit "quiet" d.md
t  "…and the commit is made"                        0 '^quiet$'           subject
t  "a failing check refuses the commit"             1 '^✘ pre-commit: scripts/check\.sh --fast failed \(exit 1\); commit refused\. Fix what it names above, then commit again\.$' commit "must not land" check-must-fail.md
t  "…with what the check said"                      0 '^✘ stub check: failing on purpose$' sh -c 'git -c user.name=t -c user.email=t@example.invalid commit -qm again 2>&1 || true'
t  "…and no commit was made"                        0 '^quiet$'           subject
git reset -q; rm -f check-must-fail.md
in_ci() { CI=true commit "from a workflow" e.md >/dev/null; tail -1 "$STUB_LOG"; }
t  "a commit made where CI is set still gets the fast check" 0 'args=\[--fast\] CI=\[\]$' in_ci
# A linked worktree: the stub runs that checkout's hook, on that checkout's files.
git worktree add -q "$T/linked" -b linked
lw=$(cd "$T/linked" && pwd -P)
linked_commit() { (cd "$T/linked" && echo x >l.md && g add -A && g commit -qm "from the worktree" 2>&1); tail -1 "$STUB_LOG"; }
t  "from a linked worktree, check.sh runs in that worktree" 0 "^$lw: args=\\[--fast\\] " linked_commit
# A branch cut before the hook existed: its checkout has no scripts/hooks/pre-commit.
g rm -q scripts/hooks/pre-commit && g commit -qm "as on an older branch" || exit 2
: >"$STUB_LOG"
t  "a checkout with no pre-commit script commits unchecked" 0 '' commit "on an older branch" f.md
t  "…the commit is made"                            0 '^on an older branch$' subject
t  "…and no check ran"                              0 '^$'                checks
git checkout -q HEAD~2 -- scripts/hooks/pre-commit && g commit -qm "the hook is back" >/dev/null 2>&1
mv scripts/check.sh "$T/check.away"
t  "a checkout with the hook and no check.sh refuses the commit" 1 "pre-commit: no scripts/check\\.sh in $here; commit refused" commit "nothing to check with" g.md

done_testing
