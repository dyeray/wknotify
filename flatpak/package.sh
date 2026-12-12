#!/usr/bin/env bash
set -euo pipefail

export GNUPGHOME
GNUPGHOME=$(mktemp -d)
trap 'rm -rf "$GNUPGHOME"' EXIT
gpg --batch --import <<< "$SIGNING_KEY"
unset SIGNING_KEY
key=$(gpg --with-colons --list-secret-keys | awk -F: '$1=="fpr" && !key {key=$10} END {print key}')
repo=$SITE/repo
url=${BASE_URL%/}/repo/
runtime=https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak build-sign --gpg-sign="$key" "$repo" "$APP" stable
flatpak build-update-repo --gpg-sign="$key" --title=wknotify "$repo"
gpg --export "$key" > "$GNUPGHOME/public.gpg"
flatpak build-bundle --runtime-repo="$runtime" --repo-url="$url" \
    --gpg-keys="$GNUPGHOME/public.gpg" "$repo" "wknotify-$VERSION-x86_64.flatpak" "$APP" stable
cat > "$SITE/wknotify.flatpakref" <<REF
[Flatpak Ref]
Name=$APP
Branch=stable
Title=wknotify
Url=$url
RuntimeRepo=$runtime
IsRuntime=false
GPGKey=$(base64 -w0 "$GNUPGHOME/public.gpg")
REF
