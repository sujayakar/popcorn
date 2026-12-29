"""Writes the disk, with the programs that a game's init loads.

usage: disk.py DISK SERVER CONSOLE FILE [GUEST]

Each of the three programs gets 32 pages. Without a file for the guest, this asks for its machine code in hex. Behind them
come up to 16 pages of FILE, which a server hands out in the `files` game, and further on a secret, which nobody can have
read from the disk in any game.
"""

import sys

PAGE = 4096
ROOM = 32 * PAGE
FILE_ROOM = 16 * PAGE
SECTOR = 512
# None of the programs can have the disk read anything from this sector on.
FIRST_SECRET = 8192
SECRET = b"This is the secret."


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


def filled(what, data, room):
    if len(data) > room:
        sys.exit(f"{what} has {len(data)} bytes, and there is room for {room}")
    return data + bytes(room - len(data))


def spread(data):
    """Programs read the disk's data port one byte at a time, and get only the first of every two. So each sector has 256
    bytes that count."""
    both = bytearray(2 * len(data))
    both[::2] = data
    return both


def main():
    disk, *others = sys.argv[1:]
    if len(others) not in (3, 4):
        sys.exit(__doc__)
    server, console, text, *guest = [read(it) for it in others]
    programs = [server, console, *(guest or [typed()])]
    public = b"".join(filled("a program", it, ROOM) for it in programs) + filled("the file", text, FILE_ROOM)
    with open(disk, "wb") as file:
        file.write(spread(public))
        file.seek(FIRST_SECRET * SECTOR)
        file.write(filled("the secret", spread(SECRET), SECTOR))


main()
