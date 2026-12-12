#!/usr/bin/env bash
# Configure the existing GitHub repository before its first master push.
set -euo pipefail
cd "$(dirname "$0")/.."
gh auth status --hostname github.com
repo=dyeray/wknotify
url=https://github.com/$repo.git
git diff --quiet master -- .github flatpak io.github.wknotify.yml || exit 1
git cat-file -e master:.github/workflows/release.yml
if ! git remote get-url origin >/dev/null 2>&1; then
    git remote add origin "git@github.com:$repo.git"
fi
case "$(git remote get-url origin)" in
    "$url"|"https://github.com/$repo"|"git@github.com:$repo.git") ;;
    *) echo 'Unexpected origin; refusing to publish.' >&2; exit 1 ;;
esac
if gh api "repos/$repo/pages" --silent 2>/dev/null; then
    gh api --method PUT "repos/$repo/pages" -f build_type=workflow --silent
else
    gh api --method POST "repos/$repo/pages" -f build_type=workflow --silent
fi
secrets=$(gh secret list -R "$repo" --json name --jq '.[].name')
if ! grep -Fxq FLATPAK_SIGNING_KEY <<< "$secrets"; then
    uid="wknotify Flatpak <dyeray@users.noreply.github.com>"
    if ! gpg --list-secret-keys "$uid" >/dev/null 2>&1; then
        gpg --batch --passphrase '' --quick-generate-key "$uid" rsa3072 sign 0
    fi
    gpg --armor --export-secret-keys "$uid" | gh secret set FLATPAK_SIGNING_KEY -R "$repo"
fi
git -c credential.helper= -c 'credential.helper=!gh auth git-credential' push origin master
