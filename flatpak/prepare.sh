#!/usr/bin/env bash
set -euo pipefail

repo=$SITE/repo
ref=app/$APP/x86_64/stable
ostree init --repo="$repo" --mode=archive
ostree remote add --repo="$repo" --no-gpg-verify published "${BASE_URL%/}/repo/"
ostree pull --repo="$repo" --mirror --depth=-1 published
ostree remote delete --repo="$repo" published

# Releases 2–4 were independent exports. Link the original app trees once.
if [[ $(ostree rev-parse --repo="$repo" "$ref") == a063bb630ae48130e91c5c50a08f82973e02d709e68aa03bef695aff211529a2 ]]; then
    legacy=$RUNNER_TEMP/legacy
    ostree init --repo="$legacy" --mode=archive
    for previous in 2 3 4; do
        bundle=wknotify-$previous-x86_64.flatpak
        gh release download "$previous" -p "$bundle" -D "$RUNNER_TEMP"
        flatpak build-import-bundle "$legacy" "$RUNNER_TEMP/$bundle"
        if (( previous == 2 )); then
            ostree pull-local --repo="$repo" "$legacy" "$ref"
        else
            timestamp=$(ostree show --repo="$legacy" "$ref" | sed -n 's/^Date: *//p')
            flatpak build-commit-from --src-repo="$legacy" --subject="wknotify $previous" \
                --timestamp="$(date -u -d "$timestamp" +%FT%TZ)" "$repo" "$ref"
        fi
    done
else
    source_commit=$(ostree show --repo="$repo" "$ref" | sed -n 's/^ *Source //p')
    if [[ $source_commit == "$GITHUB_SHA" ]] || ! git merge-base --is-ancestor "$source_commit" "$GITHUB_SHA"; then
        echo "This revision does not advance the published release." >&2
        exit 1
    fi
    previous=$(ostree cat --repo="$repo" "$ref" "/files/share/metainfo/$APP.metainfo.xml" |
        xmllint --xpath 'string(/component/releases/release[1]/@version)' -)
fi
[[ $previous =~ ^[1-9][0-9]*$ ]]
echo "$((previous + 1))" > VERSION
echo "VERSION=$((previous + 1))" >> "$GITHUB_ENV"
