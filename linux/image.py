#!/usr/bin/env python3
"""Writes the guest that is a Linux box.

usage: image.py SERVER ENTRY FOLDER OUTPUT

It is what the server's process has in its first page: the program, and further on the files in FOLDER.
"""

import os
import re
import stat
import sys
import time

FILES = 0xA0000  # `user/os` looks for them there.
MOST = 2 << 20


def archive(folder):
    """What `cpio -H newc` would write, with each folder before what is in it."""
    out = bytearray()

    def add(name, mode, data, device=(0, 0)):
        fields = [0, mode, 0, 0, 1, 0, len(data), 0, 0, *device, len(name) + 1, 0]
        out.extend(b"070701" + b"".join(b"%08x" % it for it in fields) + name.encode() + b"\0")
        out.extend(bytes(-len(out) % 4))
        out.extend(data)
        out.extend(bytes(-len(out) % 4))

    def walk(path, name):
        for it in sorted(os.listdir(path)):
            full, inner = os.path.join(path, it), name + it
            mode = os.lstat(full).st_mode
            if stat.S_ISLNK(mode):
                add(inner, 0o120777, os.readlink(full).encode())
            elif stat.S_ISDIR(mode):
                add(inner, 0o40755, b"")
                walk(full, inner + "/")
            else:
                with open(full, "rb") as file:
                    add(inner, 0o100000 | mode & 0o777, file.read())

    walk(folder, "")
    if not os.path.isdir(os.path.join(folder, "dev")):
        add("dev", 0o40755, b"")
    for name, device in {"console": (5, 1), "tty": (5, 0), "null": (1, 3), "zero": (1, 5), "disk": (8, 0)}.items():
        add("dev/" + name, 0o20666, b"", device)
    add("TRAILER!!!", 0, b"")
    return bytes(out)


def ticks_per_millisecond():
    """QEMU without KVM gives a program the host's own count of ticks. So this is for the machine that builds the image."""
    found = re.search(r"cpu MHz\s*: ([0-9.]+)", open("/proc/cpuinfo").read())
    return round(float(found[1]) * 1000) if found else 1000000


def main():
    server, entry, folder, output = sys.argv[1:]
    with open(server, "rb") as file:
        program = bytearray(file.read())
    if len(program) > FILES:
        sys.exit(f"the server has {len(program)} bytes, and there is room for {FILES}")
    # The process starts at its first byte, where the linker has a header that nothing needs.
    program[:5] = b"\xe9" + (int(entry) - 5).to_bytes(4, "little")
    files = archive(folder)
    image = program + bytes(FILES - len(program))
    for word in (len(files), int(time.time()), ticks_per_millisecond(), 0):
        image += word.to_bytes(8, "little")
    image += files
    if len(image) > MOST:
        sys.exit(f"the box has {len(image)} bytes, and there is room for {MOST}")
    with open(output, "wb") as file:
        file.write(image)


main()
