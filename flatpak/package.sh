#!/usr/bin/env bash
set -euo pipefail

repo=$SITE/repo
url=${BASE_URL%/}/repo/
runtime=https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak build-update-repo --title=wknotify "$repo"
published=$(ostree cat --repo="$repo" appstream2/x86_64 /appstream.xml |
    xmllint --xpath "string(/components/component[id='$APP']/releases/release[1]/@version)" -)
test "$published" = "$VERSION"
flatpak build-bundle --runtime-repo="$runtime" --repo-url="$url" \
    "$repo" "wknotify-$VERSION-x86_64.flatpak" "$APP" stable
cat > "$SITE/wknotify.flatpakref" <<REF
[Flatpak Ref]
Name=$APP
Branch=stable
Title=wknotify
Url=$url
RuntimeRepo=$runtime
IsRuntime=false
REF
