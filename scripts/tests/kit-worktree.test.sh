#!/usr/bin/env bash
# Cases for scripts/kit-worktree.sh, against a throwaway clone with a local bare
# origin and a stub npm that records where it ran. The script under test is a copy
# inside that clone (it works on the repo it sits in), and the stub is also the first
# npm on PATH, so a broken override still can't start a real install.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
mkdir -p "$T/bin"
cat >"$T/bin/npm" <<'STUB'
#!/usr/bin/env bash
echo "$(pwd -P): $*" >>"$STUB_LOG"
[ -z "${STUB_NPM_FAILS:-}" ] || { echo "stub: npm failed"; exit 1; }
STUB
chmod +x "$T/bin/npm"
export PATH=$T/bin:$PATH STUB_LOG=$T/npm.log KIT_WORKTREE_NPM=$T/bin/npm
[ "$(command -v npm)" = "$T/bin/npm" ] || { echo "  ✘ the stub isn't the first npm on PATH"; exit 2; }

git init -q --bare "$T/origin.git"
git init -q -b main "$T/clone"
c=$(cd "$T/clone" && pwd -P)
mkdir -p "$c/scripts"
cp "$KIT/scripts/kit-worktree.sh" "$c/scripts/" || exit 2
echo '{}' >"$c/package-lock.json"
git -C "$c" add -A && git -C "$c" commit -qm start || exit 2
git -C "$c" remote add origin "$T/origin.git" && git -C "$c" push -q origin main 2>/dev/null || exit 2
git -C "$c" remote set-head origin main
wt=$c/scripts/kit-worktree.sh
w=$(cd "$T" && pwd -P)/w
mkdir -p "$w"
npm_ran() { cat "$STUB_LOG" 2>/dev/null || echo "npm never ran"; }
branch_of() { git -C "$1" branch --show-current; }
upstream() { git -C "$1" rev-parse --abbrev-ref '@{upstream}' 2>&1 || true; }

# origin moves on after the clone's last fetch: the new branch must start from there.
git clone -q -b main "$T/origin.git" "$T/other" 2>/dev/null
(cd "$T/other" && echo more >more.md && git add -A && git commit -qm "newer on origin" && git push -q origin main 2>/dev/null) || exit 2
newer=$(git -C "$T/other" rev-parse --short HEAD)

t  "a new branch: cut from origin's default branch, as just fetched" 0 "^✔ worktree: $w/a, on the new branch feature/a, cut from origin/main \\($newer\\)\$" "$wt" "$w/a" feature/a
t  "…checked out there"                             0 '^feature/a$'       branch_of "$w/a"
t  "…with no upstream: it never tracks the base"    0 'no upstream'       upstream "$w/a"
t  "…and npm ci ran in it"                          0 "^$w/a: ci --no-audit --no-fund\$" npm_ran
t  "…it says how to remove it"                      0 "^  When you.re done: git worktree remove $w/b\$" "$wt" "$w/b" feature/b
t  "a start can be named"                           0 "on the new branch feature/c, cut from main~0 " "$wt" "$w/c" feature/c 'main~0'
git -C "$c" branch -q existing main
t  "an existing branch is checked out as it is"     0 "^✔ worktree: $w/d, on the existing branch existing " "$wt" "$w/d" existing
t  "…and a start named for one is refused"          2 "the branch existing already exists, so <start> \\(origin/main\\) wouldn.t be used" "$wt" "$w/e" existing origin/main
t  "a branch checked out elsewhere: git's refusal, and ours" 2 "git worktree add failed \\(above\\): is feature/a checked out in another worktree" "$wt" "$w/e" feature/a
t  "--detach: a commit with no branch"              0 "^✔ worktree: $w/f, detached at $newer \\(origin/main\\)\$" "$wt" "$w/f" --detach origin/main
t  "…on no branch"                                  0 '^$'                branch_of "$w/f"
# A branch only origin has (pushed from another clone): the local one starts there.
(cd "$T/other" && git switch -q -c theirs && echo pr >pr.md && git add -A && git commit -qm "a PR's commit" && git push -q origin theirs 2>/dev/null && git switch -q main) || exit 2
theirs=$(git -C "$T/other" rev-parse --short theirs)
t  "a branch only origin has: a local branch at origin's commit" 0 "^✔ worktree: $w/n, on theirs, a new local branch at origin/theirs, which it tracks \\($theirs\\)\$" "$wt" "$w/n" theirs
t  "…with that branch's files"                      0 '^pr$'              cat "$w/n/pr.md"
t  "…tracking origin's"                             0 '^origin/theirs$'   upstream "$w/n"
# (Tolerant: under run.sh --case the case above may not have run.)
git -C "$c" worktree remove --force "$w/n" >/dev/null 2>&1; git -C "$c" branch -q -D theirs >/dev/null 2>&1
t  "…and a start named for one is refused"          2 "origin has a branch theirs, so <start> \\(main\\) wouldn.t be used" "$wt" "$w/n" theirs main
# origin deletes the branch; the clone's tracking ref for it stays (no prune). origin
# has team/theirs, whose name ends in it: ls-remote with a bare name would match that.
git -C "$T/other" push -q origin :theirs main:refs/heads/team/theirs 2>/dev/null || exit 2
t  "a branch origin has deleted is a new branch from the base, whatever the stale tracking ref (or origin's team/theirs) says" 0 "^✔ worktree: $w/q, on the new branch theirs, cut from origin/main \\($newer\\)\$" "$wt" "$w/q" theirs
# origin has a branch, and asking it fails (the network, a login): a git whose
# ls-remote exits 128. The fetch still works, so the tracking ref is there.
git -C "$T/other" push -q origin main:refs/heads/flaky 2>/dev/null || exit 2
mkdir -p "$T/badgit" && real_git=$(type -P git)
# shellcheck disable=SC2016  # the stub's own "$@", written literally
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = ls-remote ] && exit 128; done\nexec "%s" "$@"\n' "$real_git" >"$T/badgit/git" && chmod +x "$T/badgit/git"
flaky() { PATH=$T/badgit:$PATH "$wt" "$w/s" flaky; }
t  "a failed ls-remote stops it, rather than read as a branch origin lacks" 2 '^✘ kit-worktree: git ls-remote origin failed \(exit 128\), so whether origin still has flaky is unknown' flaky
flaky_made() { flaky >/dev/null 2>&1; [ -e "$w/s" ] && echo made || echo none; }
t  "…and makes no worktree"                          0 '^none$' flaky_made
echo "a file" >"$w/file"
t  "a path that is a file is refused"               2 "$w/file exists and isn.t a directory" "$wt" "$w/file" feature/h
mkdir -p "$T/loose/scripts" && cp "$wt" "$T/loose/scripts/"
t  "a copy of the script outside any checkout"      2 "kit-worktree: .*/loose isn.t a git checkout" "$T/loose/scripts/kit-worktree.sh" "$w/o" feature/o
mkdir "$w/empty"
t  "an empty directory is fine"                     0 "✔ worktree: $w/empty," "$wt" "$w/empty" feature/g
t  "a directory with something in it is refused"    2 "$w/a exists and isn.t empty: name a new directory" "$wt" "$w/a" feature/h
t  "a relative directory is refused"                2 '<dir> must be an absolute path' "$wt" rel/dir feature/h
t  "a start that names no commit"                   2 'no commit named nope in this clone' "$wt" "$w/h" feature/h nope
tn "…is refused before git is asked for a worktree" 2 'git worktree add failed' "$wt" "$w/h" feature/h nope
t  "…leaves no branch behind"                       1 ''                  git -C "$c" rev-parse -q --verify refs/heads/feature/h
t  "a name git won't take as a branch"              2 "'bad..name' isn.t a valid branch name" "$wt" "$w/h" 'bad..name'
t  "one argument"                                   2 '^usage: kit-worktree\.sh' "$wt" "$w/h"
t  "--detach with no commit"                        2 '^usage: kit-worktree\.sh' "$wt" "$w/h" --detach
t  "an option where the branch goes"                2 '^usage: kit-worktree\.sh' "$wt" "$w/h" --force
failing() { STUB_NPM_FAILS=1 "$wt" "$w/i" feature/i; }
t  "npm ci fails: exit 1, and the worktree stays"   1 "npm ci failed \\(log: $w/i\\.npm\\.log\\): the worktree is there, without the pinned CLI" failing
t  "…with npm's output in the log"                  0 '^stub: npm failed$' cat "$w/i.npm.log"
slash() { STUB_NPM_FAILS=1 "$wt" "$w/p//" feature/p; }
t  "trailing slashes on the directory: the log still goes beside it" 1 "npm ci failed \\(log: $w/p\\.npm\\.log\\)" slash
t  "…and the worktree holds no stray file"          0 '^$'                git -C "$w/p" status --short
t  "…on its branch"                                 0 '^feature/i$'       branch_of "$w/i"
no_npm() { KIT_WORKTREE_NPM=$T/bin/none "$wt" "$w/j" feature/j; }
t  "no npm to run: exit 1, said"                    1 "no $T/bin/none to run npm ci with" no_npm
git -C "$c" rm -q package-lock.json && git -C "$c" commit -qm "no lock file" || exit 2
rm -f "$STUB_LOG"
t  "a commit with no lock file: npm ci is skipped, and said" 0 '^ℹ no package-lock\.json at that commit: npm ci skipped$' "$wt" "$w/k" feature/k main
t  "…npm never runs"                                0 '^npm never ran$'   npm_ran
git -C "$c" remote set-url origin "$T/gone.git"
t  "a fetch that fails stops it: the base could be stale" 2 'git fetch origin failed: a worktree cut now could start from a stale base' "$wt" "$w/l" feature/l
t  "…and nothing was created"                       0 '^absent$'          sh -c "[ -e '$w/l' ] && echo there || echo absent"
git -C "$c" remote set-url origin "$T/origin.git"
from_hook() { GIT_DIR=$T/other/.git GIT_WORK_TREE=$T/other "$wt" "$w/m" feature/m; }
t  "a hook's GIT_DIR doesn't choose the repo"       0 "✔ worktree: $w/m, on the new branch feature/m" from_hook
t  "…the branch is in this clone"                   0 ''                  git -C "$c" rev-parse -q --verify refs/heads/feature/m

done_testing
