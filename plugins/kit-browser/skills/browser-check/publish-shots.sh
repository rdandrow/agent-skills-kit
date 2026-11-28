#!/usr/bin/env bash
# Publishes screenshots as visual evidence for a PR, and prints Markdown to paste into it.
#
#   publish-shots.sh <pr-number> <image>...
#
# Each PR gets its own secret gist ("Screenshots for <owner>/<repo>#<n>"). A gist is a
# separate git repo, so nothing is added to the code repo or downloaded by its clones.
# Running again for the same PR adds to that PR's gist. The printed links are pinned to
# the gist revision just pushed, so the evidence can't change after review. Delete a
# PR's gist with `gh gist delete <id>`; its images then stop showing in the PR.
#
# Secret gists are unlisted, not private: anyone with the link can open them, and the
# PR shows them. Publish only screenshots of seeded data, never 2FA secrets, QR codes,
# recovery codes, or real user data. PNGs are converted to JPEG (macOS `sips`).
#
# Assumes one person publishes per PR at a time: concurrent runs, or another account,
# can create a second gist for the same PR.
set -euo pipefail

pr="${1:?usage: publish-shots.sh <pr-number> <image>...}"
shift
[ "$#" -gt 0 ] || { echo "no images given" >&2; exit 1; }
[[ "$pr" =~ ^[0-9]+$ ]] || { echo "PR number must be numeric: $pr" >&2; exit 1; }

repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
owner=$(gh api user -q .login)
desc="Screenshots for $repo#$pr"
work=$(mktemp -d)
created_id=
pushed=
cleanup() {
    rm -rf "$work"
    # Don't leave a README-only gist behind when a run that created it fails.
    if [ -n "$created_id" ] && [ -z "$pushed" ]; then
        gh gist delete "$created_id" --yes >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# Check names first. They go into URLs unencoded, so allow only URL-safe characters,
# and refuse two inputs that would end up with the same name (case-insensitively).
names=()
for image in "$@"; do
    [ -f "$image" ] || { echo "not a file: $image" >&2; exit 1; }
    base=$(basename "$image")
    shopt -s nocasematch
    if [[ "$base" == *.png ]] && command -v sips >/dev/null; then base="${base%.*}.jpg"; fi
    shopt -u nocasematch
    [[ "$base" =~ ^[A-Za-z0-9._-]+$ ]] ||
        { echo "use only letters, digits, '.', '_' and '-' in image names: $base" >&2; exit 1; }
    [ "$(lower "$base")" != "readme.md" ] || { echo "README.md is reserved for the gist" >&2; exit 1; }
    for seen in "${names[@]:-}"; do
        [ "$(lower "$seen")" != "$(lower "$base")" ] ||
            { echo "duplicate image name: $base (rename one, e.g. add -before)" >&2; exit 1; }
    done
    names+=("$base")
done

# Find this PR's gist (first match), or create it with a README naming the PR.
ids=$(gh api --paginate 'gists?per_page=100' -q ".[] | select(.description == \"$desc\") | .id")
id="${ids%%$'\n'*}"
if [ -z "$id" ]; then
    printf '# %s\n\nVisual evidence for https://github.com/%s/pull/%s\n' "$desc" "$repo" "$pr" \
        > "$work/README.md"
    url=$(gh gist create --desc "$desc" "$work/README.md")
    id="${url##*/}"
    created_id="$id"
    rm "$work/README.md"
fi

# Authenticate gist git operations through gh for these commands only, without
# changing the user's git config.
gitgh() { git -c credential.helper= -c 'credential.helper=!gh auth git-credential' "$@"; }
gitgh clone -q "https://gist.github.com/$id.git" "$work/gist"

existing=$(find "$work/gist" -mindepth 1 -maxdepth 1 ! -name .git -exec basename {} \; | tr '[:upper:]' '[:lower:]')
i=0
for image in "$@"; do
    base="${names[$i]}"
    i=$((i + 1))
    if printf '%s\n' "$existing" | grep -qxF "$(lower "$base")"; then
        echo "$base is already in this PR's gist; rename it to keep both" >&2
        exit 1
    fi
    if [[ "$base" == *.jpg && ! "$image" =~ \.[jJ][pP][eE]?[gG]$ ]]; then
        sips -s format jpeg -s formatOptions 80 "$image" --out "$work/gist/$base" >/dev/null
    else
        cp "$image" "$work/gist/$base"
    fi
done

git -C "$work/gist" add -A
git -C "$work/gist" commit -qm "Screenshots for PR #$pr"
gitgh -C "$work/gist" push -q origin HEAD
pushed=1
revision=$(git -C "$work/gist" rev-parse HEAD)

for name in "${names[@]}"; do
    echo "![${name%.*}](https://gist.githubusercontent.com/$owner/$id/raw/$revision/$name)"
done
