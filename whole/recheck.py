"""Has antt-core check everything again that the theorem about our boot image rests on, and prints that theorem.

    recheck.py ANTT ANTT_CORE GAME OUTPUT --files PROGRAM.mir=FILE... PROGRAM.code=FILE... --klink CACHE... --shows CACHE...
        --kernel CACHE... --init CACHE... [--server CACHE... --console CACHE...] --ulink CACHE...

Each CACHE is a folder of proofs that the checker has left. antt-core doesn't trust them: it reads each definition and
checks it from nothing. So it doesn't matter who wrote them, or what is done to them here.

For antt-core each name has to be one thing. But these were checked as several programs. Each has its own code, with its own
part of Rattle's `core`, and its own theorem in `Program`. The kernel and the others also each have a crate named `os`,
since only that name may declare system calls. So wherever a program differs from those before it, its own gets another
name here. That is as long as the old one, to leave the rest of the file as it is. All else is there once, such as what we
assume of Rattle, which both linkers' theorems have to share.
"""

import os
import re
import struct
import subprocess
import sys
import tempfile

import theorem

# How the names start that each program has for itself.
OLD = [b"Program", b"Quoted-", b"Rattle-", b"RattlePassed-", b"RattleGathered-"]
# `shows` is no program, but what puts them together, so it has nothing to rename.
NEW = {
    "klink": [],
    "shows": [],
    "kernel": [b"TheKern", b"Kernel-", b"Kernel-", b"KernelPassed-", b"KernelGathered-"],
    "init": [b"TheInit", b"InitOf-", b"InitOf-", b"InitOfPassed-", b"InitOfGathered-"],
    "server": [b"TheServ", b"Server-", b"Server-", b"ServerPassed-", b"ServerGathered-"],
    "console": [b"TheCons", b"Screen-", b"Screen-", b"ScreenPassed-", b"ScreenGathered-"],
    "ulink": [b"TheLink", b"Linker-", b"Linker-", b"LinkerPassed-", b"LinkerGathered-"],
}
ROOTS = {
    "klink": ["Program", "Rattle-klink-crate-proofs.File"],
    "shows": ["PopcornWhole.Shows"],
    "kernel": ["Program", "KernelCalls.Platform"],
    "init": ["Program", "PopcornUserHost.Platform"],
    "server": ["Program", "PopcornUserHost.Platform"],
    "console": ["Program", "PopcornUserHost.Platform"],
    "ulink": ["Program", "Rattle-ulink-crate-proofs.File"],
}
MASK = (1 << 64) - 1


def modules(caches):
    """Each module with its file.

    A crate's contracts come from the step that made them. All else comes from the check of the whole program if that
    has it, since that links its own part of each crate of the library.
    """
    found = {}
    for cache in caches:
        crate, _, step = os.path.basename(cache).partition(".")
        for folder in [cache, cache + "/long"]:
            for name in os.listdir(folder) if os.path.isdir(folder) else []:
                path = f"{folder}/{name}"
                if not name.endswith(".oantt"):
                    continue
                name = name.removesuffix(".oantt") if folder == cache else lines(path, b"module")[0]
                is_crates = name.startswith(f"Rattle-{crate}-")
                if is_crates and step == "contracts.cache":
                    rank = 0
                elif step in ["object.cache", "verdict.cache"]:
                    rank = 1
                else:
                    rank = 2 if is_crates else 3
                if name not in found or rank < found[name][0]:
                    found[name] = (rank, path)
    return {name: path for name, (_, path) in found.items()}


def lines(path, *keys):
    """The first words of the lines of these kinds at the start of a file."""
    words = []
    with open(path, "rb") as file:
        for line in file:
            if not line.startswith(b"--@"):
                break
            _, key, *rest = line.split()
            if key in keys:
                words.append(rest[0].decode())
    return words


def below(found, roots):
    """What these modules rest on, each with what it names itself."""
    named, todo = {}, list(roots)
    while todo:
        name = todo.pop()
        if name in named:
            continue
        named[name] = lines(found[name], b"import", b"saw")
        todo += named[name]
        # A crate's contracts are in pieces that name each other.
        crate, part, _ = name.partition("-contracts-'")
        if part:
            todo += [it for it in found if it.startswith(crate + part)]
    return named


def resting_on(named, is_wanted):
    above = {}
    for name, names in named.items():
        for it in names:
            above.setdefault(it, []).append(name)
    chosen, todo = set(), [it for it in named if is_wanted(it)]
    while todo:
        name = todo.pop()
        if name not in chosen:
            chosen.add(name)
            todo += above.get(name, [])
    return chosen


def content(path):
    """A file without what depends on how it was made."""
    with open(path, "rb") as file:
        # `stands` has what may be unfolded where, in an order that varies, and `head` is a checksum of all this.
        made = (b"--@ digest", b"--@ head", b"--@ kernel", b"--@ seal", b"--@ stands")
        return b"".join(line for line in file if not line.startswith(made))


def family(name):
    """The checker splits a large module into pieces, with names that start as its own does."""
    return name.partition(".")[0]


def defines_nothing(path):
    """Whether a module only passes on names of others. Each check writes such a list of what it uses of a crate below, so
    they differ, but antt-core needs none of them: each definition names the module that really has what it uses."""
    return lines(path, b"items") == ["0"] and lines(path, b"declarations") == ["0"]


def clashes(found, named, placed):
    """The families of modules to rename, and all of the program's modules that rest on them. `placed` has the files of
    the programs before it."""

    def differ(it):
        paths = [found[it], placed[it]]
        return content(paths[0]) != content(paths[1]) and not all(map(defines_nothing, paths))

    both = [it for it in named if it in placed and not os.path.samefile(found[it], placed[it])]
    families, more, own = set(), {family(it) for it in both if differ(it)}, set()
    while more - families:
        families |= more
        own = resting_on(named, lambda name: family(name) in families)
        more = {family(it) for it in own if it in placed}
    return families, own


def is_program(data, at, modules):
    """Whether what reads `Program` here is that module, and not the end of `RattleDenotation.Program`, say."""
    before = data[max(at - 200, 0) : at]
    # A dot or a letter may be the length of what starts here. Those of other programs' modules end in a module's name,
    if before.endswith(b"."):
        before = re.sub(rb"Rattle\.([^.]*)\.specs\b", rb"Rattle-\1-specs", before)
        before = re.sub(rb"Rattle\.([^.]*)\.crate\.(\w+)", rb"Rattle-\1-crate-\2", before)
        return not any(before[start:-1] in modules for start in range(len(before) - 1))
    # and only the pieces of a module have names so long that their length is a letter or a hyphen.
    return data.startswith(b"Program.piece'", at) or not re.search(rb"[A-Za-z_-]$", before)


def renamer(families, new, modules):
    """A module's name stands right behind its length, or before a dot, or alone in a line at the start of the file."""
    names = {name.encode() for name in families}
    lengths = sorted({len(name) for name in names}, reverse=True)
    starts, known = re.compile(b"|".join(map(re.escape, OLD))), dict(zip(OLD, new))

    def name_at(data, at):
        for length in lengths:
            end = at + length
            if data[at:end] in names:
                if data[at - 1 : at] == bytes([length]) or re.match(rb"[.\s\x00-\x1f]", data[end : end + 1]):
                    return data[at:end]
        return None

    def rename(data):
        parts, copied, seen = [], 0, 0
        for it in starts.finditer(data):
            at = it.start()
            name = name_at(data, at) if at >= seen else None
            if name and (name != b"Program" or is_program(data, at, modules)):
                parts += [data[copied:at], known[it[0]]]
                copied, seen = it.end(), at + len(name)
        return b"".join(parts) + data[copied:]

    return rename if names else lambda data: data


def rotate(value, by):
    return (value << by | value >> 64 - by) & MASK


def xxh64(data):
    """What a checked file has at its start, so that a reader sees damage."""
    one, two, three = 0x9E3779B185EBCA87, 0xC2B2AE3D27D4EB4F, 0x165667B19E3779F9
    four, five = 0x85EBCA77C2B2AE63, 0x27D4EB2F165667C5
    size, end = len(data), len(data) & ~31

    def step(lane, word):
        lane = lane + word * two & MASK
        return (lane << 31 | lane >> 33) * one & MASK

    if end:
        a, b, c, d = one + two & MASK, two, 0, -one & MASK
        for w, x, y, z in struct.iter_unpack("<4Q", data[:end]):
            a, b, c, d = step(a, w), step(b, x), step(c, y), step(d, z)
        total = rotate(a, 1) + rotate(b, 7) + rotate(c, 12) + rotate(d, 18) & MASK
        for lane in [a, b, c, d]:
            total = (total ^ step(0, lane)) * one + four & MASK
    else:
        total = five
    total = total + size & MASK
    rest = data[end:]
    while len(rest) >= 8:
        total = rotate(total ^ step(0, int.from_bytes(rest[:8], "little")), 27) * one + four & MASK
        rest = rest[8:]
    if len(rest) >= 4:
        total = rotate(total ^ int.from_bytes(rest[:4], "little") * one & MASK, 23) * two + three & MASK
        rest = rest[4:]
    for byte in rest:
        total = rotate(total ^ byte * five & MASK, 11) * one & MASK
    total = (total ^ total >> 33) * two & MASK
    total = (total ^ total >> 29) * three & MASK
    return total ^ total >> 32


def renamed(data, rename):
    """A checked file with the new names, and the checksum of that."""
    head, at, sizes = [], 0, {}
    while b"body" not in sizes:
        end = data.index(b"\n", at) + 1
        key, *words = data[at:end].split()[1:]
        head.append(data[at:end] if key == b"kernel" else rename(data[at:end]))
        sizes[key], at = words, end
    body = rename(data[at:])
    # The checksum leaves out its own line, and what the module shows, which stands before what it reads.
    reads = len(body) - (int(sizes[b"reads"][2]) if sizes[b"reads"][0] == b"complete" else 0)
    items = reads - int(sizes[b"shows"][0])
    summed = b"".join(it for it in head if not it.startswith(b"--@ digest ")) + body[:items] + body[reads:]
    digest = b"--@ digest xxh64:%016x\n" % xxh64(summed)
    return b"".join(digest if it.startswith(b"--@ digest ") else it for it in head) + body


def theorem_in(antt, paths):
    """The line of `antt print` that has a program's theorem."""
    for path in paths:
        with open(path, "rb") as file:
            if b"theorem" not in file.read():
                continue
        shown = subprocess.run([antt, "print", path], check=True, capture_output=True).stdout.decode()
        for line in shown.splitlines():
            if re.match(r'sealed "[^"]*\.theorem"', line):
                return line
    sys.exit("there is no theorem")


def check(antt_core, work, inputs, names):
    """What antt-core prints, but for the code of the two linkers, which is too long to read."""
    limits = ["--step-limit", "800000000000", "--memory-limit", "10GiB", "--process-memory", "13GiB"]
    # AnTT's own library declares these two axioms. The listing says after each theorem whether that uses them.
    allowed = ["--allow-native-ext", "nat,char,string", "--allow-axioms", "Prim.Axiom.lem,Prim.Axiom.ac"]
    shown = [word for name in names for word in ["--show", name]]
    command = [os.path.abspath(antt_core), "--kernel", "new", "-j", "4", *limits, *allowed, *shown, *inputs]
    listing, is_left_out = [], False
    with subprocess.Popen(command, cwd=work, stdout=subprocess.PIPE, encoding="utf-8") as process:
        for line in process.stdout:
            if line[0] not in " \n":
                is_left_out = re.match(r'(sealed |symbol )?"(Quoted|Linker)(Passed|Gathered)?-', line) is not None
            if not is_left_out:
                listing.append(line)
    text = "".join(listing)
    if process.returncode or len(re.findall(r"^-- it rests on .*; axioms: none$", text, re.M)) != len(names):
        sys.exit(f"antt-core doesn't accept the proof:\n{text[-4000:]}")
    return text


def main():
    antt, antt_core, game, output, *rest = sys.argv[1:]
    given, name = {}, None
    for it in rest:
        if it.startswith("--"):
            name = it[2:]
            given[name] = []
        else:
            given[name].append(it)
    files = {"mir": {}, "code": {}}
    for it in given.pop("files"):
        name, path = it.split("=", 1)
        program, kind = name.split(".")
        with open(path, "rb") as file:
            files[kind][program] = file.read()
    checked = {program: new for program, new in NEW.items() if program in given}

    with tempfile.TemporaryDirectory() as work:
        placed, renames, theorems = {}, {}, {}
        for program, new in checked.items():
            found = modules(given[program])
            named = below(found, ROOTS[program])
            families, own = clashes(found, named, placed)
            shared = sorted(it for it in families if not new or not it.encode().startswith(tuple(OLD)))
            if shared:
                sys.exit(f"{program} was checked with other versions of {shared}")
            all_names = {".".join(it.split(".")[:end]).encode() for it in found for end in range(1, it.count(".") + 2)}
            rename = renames[program] = renamer(families, new, all_names)
            os.mkdir(f"{work}/{program}")
            programs = []
            for number, name in enumerate(named):
                path = f"{work}/{program}/{number}.oantt"
                if name in own:
                    with open(found[name], "rb") as file:
                        data = renamed(file.read(), rename)
                    with open(path, "wb") as file:
                        file.write(data)
                    # It may have kept its own name, and only have others' names changed in it.
                    if family(name) not in families:
                        placed[name] = path
                elif name not in placed:
                    os.symlink(os.path.realpath(found[name]), path)
                    placed[name] = found[name]
                if family(name) == "Program":
                    programs.append(path)
            if programs:
                theorems[program] = theorem_in(antt, programs)

        def called(program, name):
            """A module's name, with that of its family changed as in the files."""
            return renames[program](name.encode() + b".")[:-1].decode()

        with open(f"{work}/last.core.antt", "w", encoding="utf-8") as file:
            file.write(theorem.text(theorems, files["mir"], files["code"], called, game))

        names = [theorems[it].split('"')[1] for it in ["klink", "ulink"]]
        names += ["Popcorn.image_is_correct", *[f"Popcorn.{it}_is_right" for it in theorem.PROVED[game]]]
        names.append(f"Popcorn.{theorem.LAST[game]}")
        listing = check(antt_core, work, [*checked, "last.core.antt"], names)
    shown = {**files["mir"], **{f"{name}_code": code for name, code in files["code"].items()}}
    for name, data in shown.items():
        if theorem.bytes_shown(listing, name) != data:
            sys.exit(f"the theorem is about another file than {name}")
    with open(output, "w", encoding="utf-8") as file:
        file.write(listing)


main()
