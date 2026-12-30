#!/usr/bin/env bash
# Checks the types of the server in about a second, without Bazel, so before it has built the linkers.
set -euo pipefail
cd "$(dirname "$0")/.."
rattle=third_party/rattle/rattle
crates=(core=$rattle/library/core/src/lib.rt os=linux/user/os/src/lib.rt,core server=linux/server/src/main.rt,core,os)
output=$(mktemp)
trap 'rm -f "$output"' EXIT
$rattle/build/rattle build --unproved --library-crates core,os --crate-name server --output "$output" "${crates[@]}"
