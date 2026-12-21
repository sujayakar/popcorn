#!/usr/bin/env bash
# Checks out Rattle and puts its prebuilt compiler where Bazel looks for it.
set -euo pipefail
cd "$(dirname "$0")"

release=https://github.com/sujayakar/rattle/releases/download/toolchain
# The release moves when the compiler changes, so this has to change with the submodule.
sha256=f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0
compiler=third_party/rattle/rattle/build/rattle

git submodule update --init third_party/rattle
if ! echo "$sha256  $compiler" | sha256sum --check --status 2>/dev/null; then
    mkdir -p "$(dirname "$compiler")"
    curl -fsSL -o "$compiler.new" "$release/rattle"
    echo "$sha256  $compiler.new" | sha256sum --check --quiet
    chmod +x "$compiler.new"
    mv "$compiler.new" "$compiler"
fi
