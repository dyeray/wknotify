#!/bin/sh
set -eu
cmake -S . -B build/podman -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build/podman
ctest --test-dir build/podman --output-on-failure --no-tests=error
