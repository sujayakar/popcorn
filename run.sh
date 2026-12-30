#!/usr/bin/env bash
# Builds the image and a disk with the programs, boots that in QEMU on four processors with the serial port on the terminal,
# and exits with what the kernel's `main` returned. It asks for the guest's code in hex, or takes it from a file with
# `--guest FILE`. With `--game gate`, or `driver`, `files`, `net` or `boxes`, init plays that game, which is one of
# `user/games`. In `net`, the machine has a network card, and whatever is sent to UDP port 4444 of this one goes there. In
# `boxes`, there have to be two guests, and the second one's serial port is at port 4445 of this machine, for telnet. With
# `--unverified`, it doesn't wait for the kernel's proofs. Any other options are for QEMU.
set -euo pipefail
here=$PWD
cd "$(dirname "$0")"

image=image file=kernel.img game=even guest=()
while true; do
    case "${1:-}" in
        --game) game=${2:?"which game?"}; shift 2 ;;
        --guest) guest+=("$(cd "$here" && realpath "${2:?"which file?"}")"); shift 2 ;;
        --unverified) image=unverified_image file=unverified.img; shift ;;
        *) break ;;
    esac
done
if [[ ! $game =~ ^(even|gate|driver|files|net|boxes)$ ]]; then
    echo "There is no game $game, only even, gate, driver, files, net and boxes" >&2
    exit 1
fi
if [[ $game = boxes ]] && (( ${#guest[@]} != 2 )); then
    echo "The boxes game is for two guests, each in a file: --guest ONE --guest OTHER" >&2
    exit 1
elif [[ $game != boxes ]] && (( ${#guest[@]} > 1 )); then
    echo "The game $game is for one guest" >&2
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
python3 user/disk.py "$scratch/disk.img" bazel-bin/{server,console}.bin user/games/src/Machine.antt "${guest[@]}"
card=() other=()
if [[ $game = net ]]; then
    card=(-netdev user,id=network,hostfwd=udp:127.0.0.1:4444-:4444
        -device ne2k_isa,iobase=0x300,irq=5,netdev=network,mac=52:54:00:12:34:56)
    echo "This asks the machine: echo 21 | nc -u -w1 127.0.0.1 4444"
elif [[ $game = boxes ]]; then
    other=(-serial telnet:127.0.0.1:4445,server=on,wait=on)
    echo "The machine starts once somebody sits at the second guest: telnet 127.0.0.1 4445"
fi
status=0
qemu-system-x86_64 -cpu max,+x2apic -smp 4 -m 256M -display none -serial stdio "${other[@]}" -no-reboot \
    -device isa-debug-exit,iobase=0xf4,iosize=4 \
    -drive "if=ide,format=raw,file=$scratch/disk.img" -kernel "bazel-bin/$file" "${card[@]}" "$@" || status=$?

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
    *) echo "The kernel has ended with status $(( status / 2 ))." ;;
esac
exit $(( status / 2 ))
