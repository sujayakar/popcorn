#!/usr/bin/env bash
# Boots a kernel whose worker is compiled from `../worker`. Nothing of this is proved. Any options are for QEMU.
#
# It shows the same as the real one. This has the worker double 1, 2, 3 and so on:
#     bf00000000 ffc3 4989da ba00000000 b810000000 0f0b ebe8
set -euo pipefail
cd "$(dirname "$0")/../.."

# As in the kernel's own `run.sh`
version=$(qemu-system-x86_64 --version | sed -nE '1s/.*version ([0-9]+).*/\1/p')
if (( ${version:-0} < 9 )); then
    echo "This needs QEMU 9 or later, and here is version ${version:-unknown}" >&2
    exit 1
fi

# `//klink/quick` may only be used by the top package, but anyone may name it here.
bazel build //user/prototype:mir //klink/quick
mapfile -t mir < <(bazel cquery --output=files //user/prototype:mir 2> /dev/null)
image=$(mktemp)
trap 'rm -f "$image"' EXIT
bazel-bin/klink/quick/quick kernel "$image" "${mir[@]}"

status=0
qemu-system-x86_64 -cpu max,+x2apic -smp 4 -m 128M -display none -serial stdio -no-reboot \
    -device isa-debug-exit,iobase=0xf4,iosize=4 \
    -kernel "$image" "$@" || status=$?
exit $(( status / 2 ))
