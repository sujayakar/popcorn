#!/usr/bin/env bash
# Builds the kernel, boots it in QEMU with its serial port on the terminal, and exits with what its
# `main` returned, or 127 after a trap. With `--unverified` first, it doesn't wait for the proofs. With
# `--ring3`, it is the kernel that runs processes in ring 3, which isn't proved yet. Any other options
# are for QEMU.
set -euo pipefail
cd "$(dirname "$0")"

image=image file=kernel.img
if [[ "${1:-}" == --unverified ]]; then
    image=unverified_image file=unverified.img
    shift
elif [[ "${1:-}" == --ring3 ]]; then
    image=ring3_image file=ring3.img
    shift
fi

bazel build "//:$image"
status=0
qemu-system-x86_64 -cpu max -m 128M -display none -serial stdio -no-reboot \
    -device isa-debug-exit,iobase=0xf4,iosize=4 \
    -kernel "bazel-bin/$file" "$@" || status=$?

# The device turns a byte into twice that plus one. Any even status is QEMU's own.
if (( status % 2 == 0 )); then
    echo "QEMU ended with status $status, and not by the kernel" >&2
    exit 1
fi
exit $(( status / 2 ))
