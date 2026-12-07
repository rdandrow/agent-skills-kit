#!/usr/bin/env bash
# Cases for plugins/kit-browser/skills/browser-check/publish-shots.sh, the script that
# publishes PR screenshots to a secret gist. Nothing here reaches GitHub: `gh` is a stub
# that keeps "gists" as bare repos in the scratch directory, git's own config sends
# https://gist.github.com/ there (url.<dir>.insteadOf), and `sips` is a stub, so the
# PNG-to-JPEG path runs the same on macOS and Linux.
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
publish=$KIT/plugins/kit-browser/skills/browser-check/publish-shots.sh

gists=$T/gists
mkdir -p "$gists" "$T/bin" "$T/bin-sips" "$T/shots"
# STUB_LOG is emptied between sections; STUB_ALL holds every gh call of the whole file.
export STUB_GISTS=$gists STUB_LOG=$T/gh.log STUB_ALL=$T/gh-all.log
: >"$STUB_LOG"; : >"$STUB_ALL"; : >"$gists/registry"
cat >"$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
# A stand-in for gh: a gist is a bare repo under $STUB_GISTS, listed in its registry.
echo "$*" >>"$STUB_LOG"
echo "$*" >>"$STUB_ALL"
case "$1 $2" in
	"repo view") echo "acme/site" ;;
	"api user") echo "octo" ;;
	"api --paginate")
		# The caller filters by description: print the ids whose description it names.
		while IFS=$'\t' read -r id desc; do
			case "$*" in *"\"$desc\""*) echo "$id" ;; esac
		done <"$STUB_GISTS/registry" ;;
	"gist create")
		[ -z "${STUB_CREATE_FAILS:-}" ] || { echo "stub: create failed" >&2; exit 1; }
		id="g$(($(wc -l <"$STUB_GISTS/registry") + 1))"
		git init -q --bare -b main "$STUB_GISTS/$id.git"
		tmp=$(mktemp -d); git clone -q "$STUB_GISTS/$id.git" "$tmp/c" 2>/dev/null
		cp "$5" "$tmp/c/README.md"; git -C "$tmp/c" add -A; git -C "$tmp/c" commit -qm readme
		git -C "$tmp/c" push -q origin HEAD:main; rm -rf "$tmp"
		printf '%s\t%s\n' "$id" "$4" >>"$STUB_GISTS/registry"
		[ -z "${STUB_BREAK_AFTER_CREATE:-}" ] || rm -rf "$STUB_GISTS/$id.git"   # the clone will fail
		echo "https://gist.github.com/$id" ;;
	"gist delete") grep -v "^$3	" "$STUB_GISTS/registry" >"$STUB_GISTS/registry.tmp" || true
		mv "$STUB_GISTS/registry.tmp" "$STUB_GISTS/registry" ;;
	*) echo "stub gh: unexpected: $*" >&2; exit 64 ;;
esac
STUB
chmod +x "$T/bin/gh"
# sips, as the script calls it: sips -s format jpeg -s formatOptions 80 <in> --out <out>
cat >"$T/bin-sips/sips" <<'STUB'
#!/usr/bin/env bash
echo "sips $*" >>"$STUB_LOG"
in=$7 out=$9
{ echo "converted to jpeg"; cat "$in"; } >"$out"
STUB
chmod +x "$T/bin-sips/sips"
# Send gist URLs to the scratch directory, for git as these cases run it.
printf '[url "%s/"]\n\tinsteadOf = https://gist.github.com/\n' "$gists" >"$T/gitconfig"
export GIT_CONFIG_GLOBAL=$T/gitconfig
# A PATH with the stub gh and no sips (a Linux machine), and one with the stub sips too.
# Built from links to just the tools the script and the stubs use: on macOS the real
# sips sits in /usr/bin beside them, so that directory can't be on the PATH as it is.
mkdir -p "$T/tools"
for tool in bash sh env git mktemp rm tr basename dirname find grep cp cat wc mv head sed awk sort printf; do
	path=$(type -P "$tool") || { echo "  ✘ these cases need $tool"; exit 2; }
	ln -s "$path" "$T/tools/$tool"
done
no_sips=$T/bin:$T/tools
with_sips=$T/bin-sips:$no_sips
run() { PATH=$no_sips "$publish" "$@"; }
run_sips() { PATH=$with_sips "$publish" "$@"; }
gist_files() { git --git-dir="$gists/$1.git" ls-tree --name-only HEAD | tr '\n' ' '; }
gist_head() { git --git-dir="$gists/$1.git" rev-parse HEAD; }
log() { cat "$STUB_LOG"; }
printf 'home\n' >"$T/shots/home.jpg"; printf 'menu\n' >"$T/shots/menu.jpeg"; printf 'png bytes\n' >"$T/shots/Dark.PNG"

# --- arguments, before anything is published ------------------------------------------------
t  "no arguments"                                   1 'usage: publish-shots\.sh <pr-number> <image>'  run
t  "no images"                                      1 '^no images given$'      run 12
t  "a PR number that isn't a number"                1 'PR number must be numeric: twelve' run twelve "$T/shots/home.jpg"
t  "an image that isn't a file"                     1 "not a file: $T/shots/nope.jpg" run 12 "$T/shots/nope.jpg"
cp "$T/shots/home.jpg" "$T/shots/my shot.jpg"
t  "a name that wouldn't be safe in a URL"          1 "use only letters, digits, '\\.', '_' and '-' in image names: my shot\\.jpg" run 12 "$T/shots/my shot.jpg"
cp "$T/shots/home.jpg" "$T/shots/README.md"
t  "README.md is the gist's own"                    1 'README\.md is reserved for the gist' run 12 "$T/shots/README.md"
mkdir -p "$T/other"; cp "$T/shots/home.jpg" "$T/other/HOME.jpg"
t  "two images with one name, whatever the case"    1 'duplicate image name: HOME\.jpg' run 12 "$T/shots/home.jpg" "$T/other/HOME.jpg"
cp "$T/shots/Dark.PNG" "$T/other/dark.jpg"
t  "a PNG that would convert onto another image's name" 1 'duplicate image name: dark\.jpg' run_sips 12 "$T/shots/Dark.PNG" "$T/other/dark.jpg"
none_created() { [ -s "$gists/registry" ] && echo "a gist exists" || echo "no gist"; }
t  "none of those created a gist"                   0 '^no gist$'              none_created

# --- the first run for a PR creates its gist ---------------------------------------------------
: >"$STUB_LOG"
t  "a first run prints one Markdown image per file" 0 '^!\[home\]\(https://gist\.githubusercontent\.com/octo/g1/raw/[0-9a-f]{40}/home\.jpg\)$' run 12 "$T/shots/home.jpg" "$T/shots/menu.jpeg"
t  "…the gist is named for the repo and PR"         0 'gist create --desc Screenshots for acme/site#12 ' log
t  "…and holds the images beside its README"        0 '^README\.md home\.jpg menu\.jpeg $' gist_files g1
readme() { git --git-dir="$gists/g1.git" show HEAD:README.md; }
t  "…whose README links the PR"                     0 'Visual evidence for https://github\.com/acme/site/pull/12' readme
tn "a successful run deletes nothing"               0 'gist delete'            log
# A second run adds to the same gist, and its links are pinned to the new revision.
printf 'footer\n' >"$T/shots/footer.jpg"
second() { run 12 "$T/shots/footer.jpg"; }
pinned() { out=$(second 2>&1); echo "$out"; echo "head $(gist_head g1)"; }
same_rev() { pinned | awk '/raw\// { split($0, a, "/raw/"); split(a[2], b, "/"); link = b[1] } /^head / { head = $2 } END { print (link == head) ? "pinned to the pushed revision" : "link " link " head " head }'; }
t  "a second run for the PR adds to its gist, with links pinned to what it pushed" 0 '^pinned to the pushed revision$' same_rev
t  "…in the same gist, not a second one"            0 '^README\.md footer\.jpg home\.jpg menu\.jpeg $' gist_files g1
one_gist() { wc -l <"$gists/registry" | tr -d ' '; }
t  "…one gist for the PR"                           0 '^1$'                    one_gist
t  "an image already in the PR's gist is refused"   1 "home\\.jpg is already in this PR.s gist; rename it to keep both" run 12 "$T/shots/home.jpg"
t  "…whatever its case"                             1 "HOME\\.jpg is already in this PR.s gist" run 12 "$T/other/HOME.jpg"
t  "…and the gist is left as it was"                0 '^README\.md footer\.jpg home\.jpg menu\.jpeg $' gist_files g1
tn "…an existing gist is never deleted on a failed run" 0 'gist delete'       log
t  "another PR gets its own gist"                   0 'githubusercontent\.com/octo/g2/raw/' run 13 "$T/shots/home.jpg"

# --- PNG to JPEG, where sips exists ----------------------------------------------------------------
: >"$STUB_LOG"
t  "with sips, a PNG is published as a JPEG"        0 '^!\[Dark\]\(https://gist\.githubusercontent\.com/octo/g3/raw/[0-9a-f]{40}/Dark\.jpg\)$' run_sips 14 "$T/shots/Dark.PNG"
t  "…converted, not copied"                         0 '^sips -s format jpeg -s formatOptions 80 .*/Dark\.PNG --out .*/Dark\.jpg$' log
converted() { git --git-dir="$gists/g3.git" show HEAD:Dark.jpg | head -1; }
t  "…and the gist holds the converted file"         0 '^converted to jpeg$'    converted
: >"$STUB_LOG"
t  "with sips, a JPEG is copied as it is"           0 'g4/raw/[0-9a-f]{40}/home\.jpg' run_sips 15 "$T/shots/home.jpg"
tn "…sips isn't run for it"                         0 '^sips '                 log
t  "without sips (Linux), a PNG stays a PNG"        0 'g5/raw/[0-9a-f]{40}/Dark\.PNG\)$' run 16 "$T/shots/Dark.PNG"

# --- a run that fails after creating a gist cleans up after itself ---------------------------------
: >"$STUB_LOG"
broken() { STUB_BREAK_AFTER_CREATE=1 run 17 "$T/shots/home.jpg"; }
tn "a run that fails after creating the gist prints no link" 128 'githubusercontent' broken
t  "…and deletes the gist it created"               0 '^gist delete g[0-9]+ --yes$' log
gone() { grep -c 'acme/site#17' "$gists/registry" || true; }
t  "…leaving none behind for that PR"               0 '^0$'                    gone
create_fails() { STUB_CREATE_FAILS=1 run 18 "$T/shots/home.jpg"; }
t  "a gist that can't be created stops the run"     1 'stub: create failed'    create_fails

# --- nothing real was touched -------------------------------------------------------------------------
only_stub() { grep -vE '^(repo view|api user|api --paginate|gist create|gist delete) ' "$STUB_ALL" || echo "only the stub's commands"; }
calls() { wc -l <"$STUB_ALL" | tr -d ' '; }
t  "the whole file's gh calls were recorded, not one section's" 0 '^[0-9]{2,}$' calls
t  "every gh call was one the stub knows"           0 "^only the stub.s commands$" only_stub

done_testing
