#!/usr/bin/env bash
# Checks the types of the kernel or of the server in about a second, without Bazel, so before it has built the linkers.
#     check.sh kernel | server
set -euo pipefail
cd "$(dirname "$0")/.."
rattle=third_party/rattle/rattle
crates=(core=$rattle/library/core/src/lib.rt)
case "$1" in
    kernel) crates+=(os=linux/kernel/os/src/lib.rt,core system=system/src/lib.rt,core kernel=linux/kernel/src/main.rt,core,os,system) ;;
    server) crates+=(os=linux/user/os/src/lib.rt,core pipes=linux/pipes/src/lib.rt,core \
        server=linux/server/src/main.rt,core,os,pipes) ;;
esac
output=$(mktemp)
trap 'rm -f "$output"' EXIT
$rattle/build/rattle build --unproved --library-crates core,os --crate-name "$1" --output "$output" "${crates[@]}"
