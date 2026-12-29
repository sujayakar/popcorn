#!/usr/bin/env bash
# Builds the image and a disk with the programs, boots that in QEMU on four processors with the serial port on the terminal,
# and exits with what the kernel's `main` returned. It asks for the guest's code in hex, or takes it from a file with
# `--guest FILE`. With `--game gate`, `--game driver` or `--game files`, init plays that game, which is one of `user/games`.
# With `--unverified`, it doesn't wait for the kernel's proofs. Any other options are for QEMU.
set -euo pipefail
here=$PWD
cd "$(dirname "$0")"

image=image file=kernel.img game=even guest=()
while true; do
    case "${1:-}" in
        --game) game=${2:?"which game?"}; shift 2 ;;
        --guest) guest=("$(cd "$here" && realpath "${2:?"which file?"}")"); shift 2 ;;
        --unverified) image=unverified_image file=unverified.img; shift ;;
        *) break ;;
    esac
done
if [[ $game != even && $game != gate && $game != driver && $game != files ]]; then
    echo "There is no game $game, only even, gate, driver and files" >&2
    exit 1
fi

# The kernel uses the processor's own interrupt controller in x2APIC mode, which QEMU emulates from version 9 on.
version=$(qemu-system-x86_64 --version | sed -nE '1s/.*version ([0-9]+).*/\1/p')
if (( ${version:-0} < 9 )); then
    echo "This needs QEMU 9 or later, and here is version ${version:-unknown}" >&2
    exit 1
fi

bazel build "--define=game=$game" "//:$image" //:programs
scratch=$(mktemp -d)
trap 'rm -r "$scratch"' EXIT
python3 user/disk.py "$scratch/disk.img" bazel-bin/{server,console}.bin user/games/src/Files.antt "${guest[@]}"
status=0
qemu-system-x86_64 -cpu max,+x2apic -smp 4 -m 128M -display none -serial stdio -no-reboot \
    -device isa-debug-exit,iobase=0xf4,iosize=4 \
    -drive "if=ide,format=raw,file=$scratch/disk.img" -kernel "bazel-bin/$file" "$@" || status=$?

# The device turns a byte into twice that plus one. Any even status is QEMU's own.
if (( status % 2 == 0 )); then
    echo "QEMU ended with status $status, and not by the kernel" >&2
    exit 1
fi
echo
case $(( status / 2 )) in
    0) echo "Init has exited with status 0." ;;
    1) echo "Init has aborted. You win!" ;;
    2) echo "Init has crashed." ;;
    3) echo "Time is up, and init still runs." ;;
    *) echo "The kernel has ended with status $(( status / 2 ))." ;;
esac
exit $(( status / 2 ))
