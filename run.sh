#!/usr/bin/env bash
# Builds the image, boots it in QEMU on two processors with the first one's serial port on the terminal, and exits
# with what the first kernel's `main` returned, or 127 after a trap. With `--unverified`, it doesn't wait for the
# proofs. With `--both`, it waits until you connect to the second one's port, too. Any other options are for QEMU.
set -euo pipefail
cd "$(dirname "$0")"

image=image file=kernel.img
# Without `--both`, nobody types at the second processor, so its kernel waits for ever.
second=null
while true; do
    case "${1:-}" in
        --unverified) image=unverified_image file=unverified.img ;;
        --both) second=telnet:127.0.0.1:4555,server=on,wait=on ;;
        *) break ;;
    esac
    shift
done

# The kernels use the processor's own interrupt controller in x2APIC mode, which QEMU emulates from version 9 on.
version=$(qemu-system-x86_64 --version | sed -nE '1s/.*version ([0-9]+).*/\1/p')
if (( ${version:-0} < 9 )); then
    echo "This needs QEMU 9 or later, and here is version ${version:-unknown}" >&2
    exit 1
fi

bazel build "//:$image"
if [[ "$second" != null ]]; then
    echo "In another terminal, run: telnet 127.0.0.1 4555"
fi
status=0
qemu-system-x86_64 -cpu max,+x2apic -smp 2 -m 128M -display none -serial stdio -serial "$second" -no-reboot \
    -device isa-debug-exit,iobase=0xf4,iosize=4 \
    -kernel "bazel-bin/$file" "$@" || status=$?

# The device turns a byte into twice that plus one. Any even status is QEMU's own.
if (( status % 2 == 0 )); then
    echo "QEMU ended with status $status, and not by the kernel" >&2
    exit 1
fi
exit $(( status / 2 ))
