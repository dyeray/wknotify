#!/usr/bin/env bash
set -euo pipefail

repo=$SITE/repo
url=${BASE_URL%/}
previous=0
status=$(curl -sS --retry 3 -o "$SITE/source" -w '%{http_code}' "$url/source")
case "$status" in
    200)
        source_commit=$(cat "$SITE/source")
        [[ $source_commit =~ ^[0-9a-f]{40}$ ]]
        if [[ $source_commit == "$GITHUB_SHA" ]] || ! git merge-base --is-ancestor "$source_commit" "$GITHUB_SHA"; then
            echo "This revision does not advance the published release." >&2
            exit 1
        fi
        ostree init --repo="$repo" --mode=archive
        ostree remote add --repo="$repo" --no-gpg-verify published "$url/repo/"
        ostree pull --repo="$repo" --mirror --depth=-1 published
        ostree remote delete --repo="$repo" published
        previous=$(ostree cat --repo="$repo" "app/$APP/x86_64/stable" "/files/share/metainfo/$APP.metainfo.xml" |
            xmllint --xpath 'string(/component/releases/release[1]/@version)' -)
        [[ $previous =~ ^[1-9][0-9]*$ ]]
        ;;
    404)
        if git rev-parse --verify --quiet refs/tags/1 >/dev/null && [[ $(git rev-list -1 refs/tags/1) != "$GITHUB_SHA" ]]; then
            echo "Published Flatpak history is missing." >&2
            exit 1
        fi
        ;;
    *) echo "Cannot read published revision (HTTP $status)." >&2; exit 1 ;;
esac
echo "$GITHUB_SHA" > "$SITE/source"
echo "$((previous + 1))" > VERSION
echo "VERSION=$((previous + 1))" >> "$GITHUB_ENV"
