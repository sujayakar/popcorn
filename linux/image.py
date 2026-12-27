#!/usr/bin/env python3
"""Puts the boot image together.

usage: image.py KERNEL BOOT0 BOOT1 BOOT2 BOOT3 SERVER ENTRY FOLDER OUTPUT

`//klink/quick` has linked KERNEL with today's boot stubs, so this puts ours in their places. Behind the last core's
region, at 32 MiB, comes the first process, in pages that the kernel takes as they are: one with its registers, and
then its memory. That is the program, its stack, and the files in FOLDER.
"""

import os
import re
import stat
import sys
import time

LOADED_AT = 1 << 20
REGION = 8 << 20
STUB = 0x6000
ENTRY_SLOT = slice(0x100, 0x104)  # Where the first stub has the address of the kernel's entry
FRAMES = 32 << 20

PAGE = 4096
START = 0x8000000  # Where a process has its first page
STACK_END = 0x7F0000  # From there on
STACK = 2 << 20
FILES = 0x800000  # `user/os` looks for them there.
MOST = 3200 * PAGE  # The server has other uses for what is above.

# In the page with the registers, as in the kernel's `registers.rt`
RBX, VECTOR, RIP, RSP, COUNT = 13, 15, 17, 20, 511
MXCSR = 0x200 + 24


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
    for name, device in {"console": (5, 1), "tty": (5, 0), "null": (1, 3), "zero": (1, 5)}.items():
        add("dev/" + name, 0o20666, b"", device)
    add("TRAILER!!!", 0, b"")
    return bytes(out)


def ticks_per_millisecond():
    """QEMU without KVM gives a program the host's own count of ticks. So this is for the machine that builds the image."""
    found = re.search(r"cpu MHz\s*: ([0-9.]+)", open("/proc/cpuinfo").read())
    return round(float(found[1]) * 1000) if found else 1000000


def first_process(program, entry, folder):
    if len(program) > STACK_END - STACK:
        sys.exit("the server is too large")
    files = archive(folder)
    memory = bytearray(FILES)
    memory[: len(program)] = program
    for word in (len(files), int(time.time()), ticks_per_millisecond(), 0):
        memory += word.to_bytes(8, "little")
    memory += files
    memory += bytes(-len(memory) % PAGE)
    if len(memory) > MOST:
        sys.exit("the files are too large")

    registers = bytearray(PAGE)
    top = START + STACK_END
    for at, word in {RBX: top - STACK, VECTOR: 32, RIP: START + entry, RSP: top, COUNT: len(memory) // PAGE}.items():
        registers[8 * at : 8 * at + 8] = word.to_bytes(8, "little")
    registers[MXCSR : MXCSR + 4] = (0x1F80).to_bytes(4, "little")
    return bytes(registers + memory)


def main():
    kernel, *stubs, program, entry, folder, output = sys.argv[1:]
    image = bytearray(open(kernel, "rb").read())
    for core, path in enumerate(stubs):
        stub = bytearray(open(path, "rb").read())
        if len(stub) != STUB:
            sys.exit(f"{path} isn't a boot stub")
        at = core * REGION
        if core == 0:
            stub[ENTRY_SLOT] = image[ENTRY_SLOT]
        image[at : at + STUB] = stub
    image += bytes(FRAMES - LOADED_AT - len(image))
    image += first_process(open(program, "rb").read(), int(entry), folder)
    with open(output, "wb") as file:
        file.write(image)


main()
