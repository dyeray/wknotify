#!/bin/sh
set -eu

cd "$(dirname "$0")"
# Keep dependencies in a separate container for each checkout.
name="wknotify-build-$(pwd -P | cksum | cut -d' ' -f1)"
if ! podman container exists "$name"; then
    podman create --name "$name" -v "$PWD:/workspace:Z" -w /workspace \
        registry.fedoraproject.org/fedora:44 sh -ec '
            if ! sha256sum --status -c /var/tmp/wknotify-packages 2>/dev/null; then
                dnf install -y $(cat build-packages.txt)
                sha256sum build-packages.txt > /var/tmp/wknotify-packages
            fi
            exec sh build-project.sh
        ' >/dev/null
fi
exec podman start --attach "$name"
