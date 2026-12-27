#!/usr/bin/env bash
# Boots the Linux box in QEMU, with the serial port on the terminal. Nothing of this is proved.
#
#     run.sh hello     one program that makes two of Linux's calls
#     run.sh pipe      two of our own programs, joined by a pipe and then by a file
#     run.sh shell     BusyBox, which `busybox.sh` has to have built. Ctrl-A and then X leaves QEMU, and so does `exit`.
#
# With `--image FILE` after that, it only writes the image. Any other options are for QEMU.
set -euo pipefail
cd "$(dirname "$0")/.."

what=${1:?hello, pipe or shell}
shift
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# `//klink/quick` may only be used by the top package, but anyone may name it here.
bazel build --jobs=3 //linux/kernel:mir //linux/server:mir //linux/linker //klink/quick
files_of() { bazel cquery --output=files "$1" 2> /dev/null; }
mapfile -t kernel < <(files_of //linux/kernel:mir)
mapfile -t server < <(files_of //linux/server:mir)
bazel-bin/klink/quick/quick kernel "$work/kernel" "${kernel[@]}"
entry=$(bazel-bin/linux/linker/linker server "$work/server" "${server[@]}")

stubs=()
for core in 0 1 2 3; do
    region=$((core * 0x800000))
    as --64 --defsym REGION=$region -o "$work/boot.o" linux/boot/boot.S
    ld -m elf_x86_64 -Ttext="$(printf 0x%x $((region + 0x100000)))" -e begin --oformat binary -o "$work/boot$core" "$work/boot.o"
    stubs+=("$work/boot$core")
done

files=$work/files
mkdir -p "$files"/{bin,tmp}
for source in linux/programs/*.c; do
    # A program has its memory from 128 MiB on.
    gcc -static -nostdlib -nostartfiles -ffreestanding -fno-stack-protector -mgeneral-regs-only -Os -Wall -Wextra \
        -Wl,-Ttext-segment=0x8000000 -Wl,--build-id=none -s -o "$files/bin/$(basename "$source" .c)" "$source"
done
case $what in
    hello) cp "$files/bin/hello" "$files/init" ;;
    pipe) cp "$files/bin/join" "$files/init" ;;
    shell) cp -a linux/box/. "$files/" ;;
    *) echo "There is no box called $what" >&2; exit 2 ;;
esac
python3 linux/image.py "$work/kernel" "${stubs[@]}" "$work/server" "$entry" "$files" "$work/image"

if [[ "${1:-}" == --image ]]; then
    cp "$work/image" "$2"
    exit
fi
version=$(qemu-system-x86_64 --version | sed -nE '1s/.*version ([0-9]+).*/\1/p')
if (( ${version:-0} < 9 )); then
    echo "This needs QEMU 9 or later, and here is version ${version:-unknown}" >&2
    exit 1
fi
status=0
qemu-system-x86_64 -cpu max,+x2apic -smp 4 -m 128M -display none -serial mon:stdio -no-reboot \
    -device isa-debug-exit,iobase=0xf4,iosize=4 \
    -kernel "$work/image" "$@" || status=$?
# The device turns a byte into twice that plus one. It is what the first program ended with.
exit $(( status / 2 ))
