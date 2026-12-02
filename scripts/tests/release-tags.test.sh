#!/usr/bin/env bash
# Cases for scripts/release-tags.sh, against a throwaway remote. `claude plugin tag` is
# replaced by a stub on PATH that makes the same annotated tag, so these cases cover
# the script's own rules (what needs a tag, where it may be made, a reused version),
# not the CLI.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
script=$KIT/scripts/release-tags.sh
g() { git -c user.name=t -c user.email=t@example.invalid "$@"; }

# The stub: claude plugin tag <dir> [--dry-run] -m <format>. STUB_FAIL makes it refuse.
mkdir -p "$T/bin"
cat >"$T/bin/claude" <<'STUB'
#!/usr/bin/env bash
[ "$1 $2" = "plugin tag" ] || { echo "stub: unexpected: $*" >&2; exit 64; }
dir=$3; shift 3; dry=0
while [ $# -gt 0 ]; do case "$1" in --dry-run) dry=1 ;; -m) shift ;; esac; shift; done
[ -z "${STUB_FAIL:-}" ] || { echo "stub: marketplace entry disagrees"; exit 1; }
name=$(jq -r .name "$dir/.claude-plugin/plugin.json"); version=$(jq -r .version "$dir/.claude-plugin/plugin.json")
[ $dry -eq 1 ] || git -c user.name=t -c user.email=t@example.invalid tag -a "$name--v$version" -m "$name $version"
STUB
chmod +x "$T/bin/claude"
PATH=$T/bin:$PATH

# A remote with two plugins on main: alpha 1.0.0 (tagged) and beta 0.2.0 (not tagged).
remote=$T/remote.git
git init -q --bare "$remote"
repo=$T/repo
git init -q -b main "$repo"
cd "$repo" || exit 2
plugin() { mkdir -p "plugins/$1/.claude-plugin" "plugins/$1/skills"; printf '{"name": "%s", "version": "%s"}\n' "$1" "$2" >"plugins/$1/.claude-plugin/plugin.json"; }
plugin alpha 1.0.0; plugin beta 0.2.0
echo "one" >plugins/alpha/skills/a.md
g add -A && g commit -qm "two plugins"
git remote add origin "$remote"
g tag -a alpha--v1.0.0 -m "alpha 1.0.0"
git push -q origin main alpha--v1.0.0
git tag -d alpha--v1.0.0 >/dev/null    # the remote's tags are what counts, not local ones

# --- what needs a tag -----------------------------------------------------------------
t  "--list prints the untagged version"            0 '^beta--v0\.2\.0$'  "$script" --list
tn "…and not the tagged one"                       0 'alpha'             "$script" --list
t  "--dry-run asks the CLI and tags nothing"       0 'would tag beta--v0\.2\.0' "$script" --dry-run
tn "…no local tag was made"                        0 'beta'              git tag
refuse() { STUB_FAIL=1 "$script" "$@"; }
t  "--dry-run reports a refusal by the CLI"        1 'would refuse beta--v0\.2\.0' refuse --dry-run

# --- creating ---------------------------------------------------------------------------
t  "a CLI failure is reported, with its output"    1 'claude plugin tag failed for beta--v0\.2\.0' refuse
t  "…including what the CLI said"                  1 'marketplace entry disagrees' refuse
t  "create: makes the tag and prints its name"     0 '^beta--v0\.2\.0$'  "$script"
t  "…as a local tag at HEAD"                       0 "^$(git rev-parse HEAD)\$" git rev-parse 'beta--v0.2.0^{commit}'
tn "…and never pushes it"                          0 'beta'              git ls-remote --tags origin
t  "create again: the local tag at HEAD is fine"   0 '^beta--v0\.2\.0$'  "$script"

# A local tag of that name somewhere else is an error, not silently reused.
echo "two" >>plugins/alpha/skills/a.md; plugin alpha 1.1.0
g add -A && g commit -qm "alpha 1.1.0" && git push -q origin main
t  "a local tag at another commit is refused"      1 'local beta--v0\.2\.0 already exists at' "$script"
git tag -d beta--v0.2.0 >/dev/null
t  "after deleting it, both versions are created"  0 'alpha--v1\.1\.0'   "$script"
git push -q origin alpha--v1.1.0 beta--v0.2.0
t  "everything tagged: nothing listed"             0 'already tagged on origin' "$script" --list
tn "…and no tag names printed"                     0 '^(alpha|beta)--v'  "$script" --list

# --- only merged commits ------------------------------------------------------------------
git switch -q -c feature
plugin beta 0.3.0; g add -A && g commit -qm "beta 0.3.0 on a branch"
t  "create on a branch that isn't on main"         1 "isn't on origin/main"  "$script"
t  "--list still works there"                      0 '^beta--v0\.3\.0$'  "$script" --list
git switch -q main

# An older commit of main may be tagged (a second merge landed before the job ran).
git merge -q --ff-only feature && git push -q origin main
echo "later" >README.md; g add -A && g commit -qm "later" && git push -q origin main
git switch -q --detach HEAD~1
t  "an earlier commit of main can be tagged"       0 '^beta--v0\.3\.0$'  "$script"
git push -q origin beta--v0.3.0
git switch -q main

# --- a reused version -----------------------------------------------------------------------
echo "changed without a bump" >plugins/beta/skills/b.md; g add -A && g commit -qm "beta changed, same version" && git push -q origin main
t  "a plugin changed since its version's tag"      1 'plugins/beta changed since beta--v0\.3\.0' "$script" --list
t  "…says the version was reused"                  1 'version was reused' "$script" --list
plugin beta 0.3.1; g add -A && g commit -qm "beta 0.3.1" && git push -q origin main
t  "bumping it clears the error"                   0 '^beta--v0\.3\.1$'  "$script" --list

# --- things that can't be read ------------------------------------------------------------------
echo '{"name": "gamma"}' >"$T/gamma.json"; mkdir -p plugins/gamma/.claude-plugin; cp "$T/gamma.json" plugins/gamma/.claude-plugin/plugin.json
t  "a manifest without a version"                  1 "can't read a name and version from plugins/gamma" "$script" --list
rm -rf plugins/gamma
t  "a remote that doesn't exist"                   2 "can't fetch main and tags from nowhere" "$script" --list --remote nowhere
git init -q --bare "$T/empty.git"; git remote add empty "$T/empty.git"
t  "a remote with no main"                         2 "can't fetch|has no main" "$script" --list --remote empty
with_other_remote() { git remote add other "$remote" 2>/dev/null; "$script" --list --remote other; }
t  "--remote picks another remote"                 0 '^beta--v0\.3\.1$'  with_other_remote
t  "--remote needs a name"                         2 'needs a name'      "$script" --remote
t  "an unknown argument"                           2 'usage'             "$script" --nope

# A local tag with a remote tag's name, at another commit, can't block reading the remote.
g tag -a alpha--v1.0.0 -m "a stale local copy" HEAD
t  "a clashing local tag doesn't break --list"     0 '^beta--v0\.3\.1$'  "$script" --list

done_testing
