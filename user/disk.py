"""Writes the disk, with the programs that a game's init loads.

usage: disk.py DISK SERVER CONSOLE FILE [GUEST [OTHER]]

The server and the console get 32 blocks of 4 KiB each. Then come up to 16 blocks of FILE, which a server hands out in the
`files` game, and further on the guest, of up to 512 blocks. Without a file for it, this asks for its machine code in hex.
The `boxes` game has no programs of ours, and its other guest is in their place.
Behind all that is a secret, which nobody can have read from the disk in any game.
"""

import sys

BLOCK = 4096
ROOM = 32 * BLOCK
FILE_ROOM = 16 * BLOCK
GUEST = 512 * BLOCK
GUEST_ROOM = 512 * BLOCK
SECTOR = 512
# None of the programs can have the disk read anything from this sector on.
FIRST_SECRET = 65536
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
    if len(others) not in (3, 4, 5):
        sys.exit(__doc__)
    server, console, text, *guest = [read(it) for it in others]
    first = guest[0] if guest else typed()
    if len(guest) == 2:
        public = filled("the other guest", guest[1], GUEST)
    else:
        public = filled("the server", server, ROOM) + filled("the console", console, ROOM)
        public += filled("the file", text, FILE_ROOM)
    public += bytes(GUEST - len(public)) + filled("the guest", first, GUEST_ROOM)
    with open(disk, "wb") as file:
        file.write(spread(public))
        file.seek(FIRST_SECRET * SECTOR)
        file.write(filled("the secret", spread(SECRET), SECTOR))


main()
