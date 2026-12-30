#!/usr/bin/env bash
# Boots a Linux box in QEMU, as the guest of the `files` game, or two of them. What is in a box isn't proved.
#
#     run.sh hello     one program that makes two of Linux's calls
#     run.sh pipe      two of our own programs, joined by a pipe and then by a file
#     run.sh shell     BusyBox, which `busybox.sh` has to have built. `exit` ends the machine.
#     run.sh boxes     BusyBox twice, in the `boxes` game. Each has a serial port, and the second one's is for telnet.
#
# With `--guest FILE` after that, it only writes the guest. Any other options are for `../run.sh`.
set -euo pipefail
here=$PWD
cd "$(dirname "$0")/.."

what=${1:?hello, pipe, shell or boxes}
shift
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

bazel build //linux/server:mir //linux/linker
mapfile -t server < <(bazel cquery --output=files //linux/server:mir 2> /dev/null)
entry=$(bazel-bin/linux/linker/linker server "$work/server" "${server[@]}")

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
    shell | boxes) cp -a linux/box/. "$files/" ;;
    *) echo "There is no box called $what" >&2; exit 2 ;;
esac
python3 linux/image.py "$work/server" "$entry" "$files" "$work/guest"

if [[ "${1:-}" == --guest ]]; then
    cp "$work/guest" "$(cd "$here" && realpath "$2")"
    exit
fi
if [[ $what = boxes ]]; then
    ./run.sh --game boxes --guest "$work/guest" --guest "$work/guest" "$@"
else
    ./run.sh --game files --guest "$work/guest" "$@"
fi
