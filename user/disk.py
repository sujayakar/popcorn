"""Writes a disk with the programs that a game's init loads.

usage: disk.py DISK SERVER CONSOLE [GUEST]

Each of the three programs gets 32 pages. Without a file for the guest, this asks for its machine code in hex.
"""

import sys

ROOM = 32 * 4096


def read(path):
    with open(path, "rb") as file:
        return file.read()


def typed():
    print("Type the machine code of a process, in hex, for init to run:", flush=True)
    line = sys.stdin.readline()
    digits = "".join(it for it in line if it in "0123456789abcdefABCDEF")
    if len(digits) % 2 == 1:
        sys.exit("that is an odd number of hex digits")
    return bytes.fromhex(digits)


def main():
    disk, *others = sys.argv[1:]
    if len(others) not in (2, 3):
        sys.exit(__doc__)
    programs = [read(it) for it in others]
    if len(programs) == 2:
        programs.append(typed())
    data = b""
    for code in programs:
        if len(code) > ROOM:
            sys.exit(f"a program has {len(code)} bytes, and there is room for {ROOM}")
        data += code + bytes(ROOM - len(code))

    # Init reads the disk's data port one byte at a time, and gets only the first of every two. So each sector has 256
    # bytes that count.
    spread = bytearray(2 * len(data))
    spread[::2] = data
    with open(disk, "wb") as file:
        file.write(spread)


main()
