"""The last step of the proof, as antt's core text: the MIR of the kernel and of the game's programs, byte for byte, the
code that init has the digests of, that of the two linkers, and the theorems about what those write. They have one premise
about Rattle, `RattleIsVerified` in `../toolchain/specs/Builds.antt`. The others only say what was done: which files Rattle
wrote, and what the linkers' runs read and wrote.

Nothing here is trusted. If any of it is wrong, antt-core refuses it, or shows another theorem than the one wanted.
"""

import re
import sys

PAGE = 4096
# The programs whose proofs a game's theorem rests on, in the order of their numbers. All others may do whatever they like.
PROVED = {
    "Even": ["init", "server", "console"],
    "Gate": ["init", "server", "console"],
    "Driver": ["init"],
    "Files": ["init", "server"],
    "Net": ["init", "server"],
    "Boxes": ["init"],
}
# What a server keeps in the games that have the rules of `../user/games/src/Keeper.antt`
KEPT = {
    "Files": "the_disk",
    "Net": "the_card",
}
# What the last theorem is called
LAST = {
    "Even": "shows_only_lines",
    "Gate": "shows_only_lines",
    "Driver": "init_never_aborts",
    "Files": "only_reads_the_disk",
    "Net": "only_sends_answers",
    "Boxes": "each_box_is_on_its_own",
}
CONTENTS = "Rattle-mir_file-specs.Lemmas.Contents"
TARGET = '("RattleSpecs.ThisTarget.targeting" "RattleLanguage.Target.x86_64")'
NAT = '"Prim.Native.Nat.ℕ"'
CODE = '"RattleGuarantees.Crates.CrateCode"'


BOOL = '"std.Bool.Bool"'
FALSE = '"std.Bool.false"'
TRUE = '"std.Bool.true"'


def _named(name):
    return f'"Popcorn.{name}"'


def _list(kind):
    return f'"std.List.Defs.List" {{0}} {kind}'


def _nat(value):
    return f"(\\nat {value})"


def _equal(kind, left, right):
    return f'"std.Path.◌≡◌" {{0}} ({kind}) ({left}) ({right})'


def _numbers(values):
    items = "".join(f'"std.List.Defs.◌∷◌" {_nat(it)} (\n ' for it in values)
    return items + '"std.List.Defs.[]"' + ")" * len(values)


def _items(lists):
    """A list of these lists"""
    lists = list(lists)
    return "(" + "".join(f'"std.List.Defs.◌∷◌" {it} (' for it in lists) + '"std.List.Defs.[]"' + ")" * len(lists) + ")"


def _append(first, rest):
    return f'"std.List.Defs.◌++◌" {{0}} {NAT} {first} {rest}'


def _define(name, kind, value):
    return f'"Popcorn.{name}" : {kind}\n"Popcorn.{name}" = {value}\n'


def _by_computing(name, kind, left, right, reading):
    """An equation that holds because both sides compute to the same, once what reads a file is unfolded."""
    symbol = f'"Popcorn.@{{{name}}}"'
    return "\n".join([
        f'symbol {symbol} ≤ Υ "{reading}.Reading"',
        f'"Popcorn.{name}.@unfolding" : [Υ {symbol}] → {_equal(kind, left, right)}',
        f'"Popcorn.{name}.@unfolding" = λ[Υ {symbol}]. "std.Path.refl" {{0}} ({kind}) ({right})',
        f'sealed "Popcorn.{name}" : Sub ({_equal(kind, left, right)}) [Υ {symbol} ↦ "Popcorn.{name}.@unfolding" *]\n',
    ])


def _limits(depth):
    return f"(record {{max_type_depth = {_nat(depth)}}})"


def _crates(statement):
    """The code of all crates that the theorem about a program is about, in its order."""
    code = f'"RattleGenerated.Terms.nil" {{0}} {CODE}'
    for it in reversed(re.findall(r'"(?:Kernel|InitOf|Server|Screen|Linker|Quoted)-[^"]*\.code"', statement)):
        code = f'"RattleGenerated.Terms.cons" {{0}} {CODE} {it} ({code})'
    return code


def _bytes(name, whole, data):
    """These bytes as `whole`. antt would nest too deep in one list of all, so each page has its own."""
    pages = [data[at : at + PAGE] for at in range(0, len(data), PAGE)]
    parts = [_define(f"{name}.page{number}", _list(NAT), _numbers(page)) for number, page in enumerate(pages)]
    joined = f'"Popcorn.{name}.page{len(pages) - 1}"'
    for number in reversed(range(len(pages) - 1)):
        joined = _append(f'"Popcorn.{name}.page{number}"', f"({joined})")
    return [*parts, _define(whole, _list(NAT), joined)]


def _file(name, mir, statement, contents):
    """The file of MIR `name`, whose bytes are `mir`, and what it has. `statement` is the line of the theorem about that program
    in what `antt print` shows."""
    limits = _limits(int.from_bytes(mir[:4], "little"))
    main = _nat(int.from_bytes(mir[4:12], "little"))
    body, end = mir[:-8], mir[-8:]

    parts = _bytes(name, f"{name}.body", body)
    parts.append(_define(f"{name}.end", _list(NAT), _numbers(end)))
    parts.append(_define(f"{name}.file", _list(NAT), _append(f'"Popcorn.{name}.body"', f'"Popcorn.{name}.end"')))

    parts.append(_define(f"{name}.code", _list(CODE), _crates(statement)))

    checksum = f'"{contents}.checksum" "Popcorn.{name}.body"'
    parts.append(_by_computing(f"{name}.has_its_checksum", _list(NAT), checksum, f'"Popcorn.{name}.end"', contents))
    found = f'"std.Option.Option" {{0}} (("RattleLanguage.Limits.CompilationConfig" × {NAT}) × {_list(CODE)})'
    code_from = f'"{contents}.code_from" "Popcorn.{name}.body"'
    has = f'"std.Option.some" (record {{0 = record {{0 = {limits}; 1 = {main}}}; 1 = "Popcorn.{name}.code"}})'
    parts.append(_by_computing(f"{name}.has_the_code", found, code_from, has, contents))
    given = f'"Popcorn.{name}.body" "Popcorn.{name}.end" {limits} {main} "Popcorn.{name}.code"'
    return parts, limits, main, (given, f'"Popcorn.{name}.has_its_checksum" "Popcorn.{name}.has_the_code"')


def _linker(name, statement, code):
    """The code of a linker, from the theorem about it. It may have any sizes of stacks."""
    number = r"\(lit nat \[([0-9a-f ]+)\]\)"
    depth, main = [
        int.from_bytes(bytes.fromhex(re.search(it, statement)[1]), "little")
        for it in [r"\(max_type_depth " + number, number + r"\) \(\(\(def \"RattlePlatform\.Platform\.claim_on\""]
    ]
    return _define(
        name,
        f'"RattleBehavior.Budget.RuntimeConfig" → {code}',
        f"λ config. record {{limits = {_limits(depth)}; config = config; crates = {_crates(statement)};"
        f" main = {_nat(main)}}}",
    )


def _theorem(statement):
    return re.match(r'sealed ("[^"]*\.theorem")', statement)[1]


def text(theorems, mirs, code, called, game):
    """`theorems` has the line of the theorem about each program, and `mirs` its file. `code` has what
    ulink made of those that init loads. `called` has the names of modules in the
    check of one program, as they are here. `game` is one of those above."""
    parts, limits, main, of_kernel = _file("kernel", mirs["kernel"], theorems["kernel"], called("klink", CONTENTS))
    given = {}
    for it in PROVED[game]:
        more, *given[it] = _file(it, mirs[it], theorems[it], called("ulink", CONTENTS))
        parts += more

    # Both linkers' theorems have to be about the same assumption, and the same runs.
    builds, runs = "Rattle-toolchain-specs.Builds", "Rattle-toolchain-specs.Runs"
    for it in [builds, runs]:
        if not called("klink", it) == called("ulink", it) == it:
            sys.exit(f"there are two of {it}")
    parts += [_linker(it, theorems[it], f'"{builds}.Code"') for it in ["klink", "ulink"]]

    # The kernel has init's code as words. The others are as ulink wrote them.
    the_init = f'"{called("kernel", "Rattle-compiled-specs")}.the_init"'
    init_code = f'"{called("kernel", "Rattle-compiled-specs")}.init_code"'
    written = {"init": f'("PopcornWhole.Spelled.as_bytes" {init_code})'}
    digests_known = {}
    computing = "PopcornWhole.Disk"
    for it, data in code.items():
        parts += _bytes(f"{it}_code", f"{it}_code", data)
        written[it] = f'"Popcorn.{it}_code"'
        digests = f'"{called("init", "Rattle-digests-types")}.{it.upper()}"'
        parts.append(_by_computing(f"{it}_is_program", BOOL, f'"{computing}.is_program" {written[it]}', TRUE, computing))
        parts.append(
            _by_computing(f"{it}_has_digests", _list(NAT), f'"{computing}.digests_of" {written[it]}', digests, computing))
        digests_known[it] = digests

    file = lambda it: f"({it} : {_list(NAT)})"
    executable = lambda it: f'("{builds}.executable" ({_named(it)} {it}s_sizes))'
    an_object = lambda it: f'("{builds}.object" {_named(f"{it}.file")})'
    ran = lambda it, *files: f'"{runs}.Ran" ({_named(it)} {it}s_sizes) {" ".join(files)}'
    a_proof_of = lambda it, level: f'"Prim.∥◌∥₁" {{{level}}} ({it})'
    rattle_is_verified = [
        f'(Wrote : "{builds}.Build" → {_list(NAT)} → Type 0)',
        f'(rattle : "{builds}.RattleIsVerified" Wrote)',
    ]

    def built(linker):
        return [
            f'({linker}s_sizes : "RattleBehavior.Budget.RuntimeConfig")',
            file(linker), f"(wrote_{linker} : Wrote {executable(linker)} {linker})",
        ]

    def run_of(linker, program, output):
        """That a linker, as Rattle wrote it, has read the object that Rattle wrote for a program, and what it wrote."""
        return [
            file(program), f"(wrote_{program} : Wrote {an_object(program)} {program})",
            f"(ran_{linker}_on_{program} : {ran(linker, linker, program, output)})",
        ]

    def theorem(name, premises, goal, proof, level=0):
        names = " ".join(re.match(r"\((\w+) :", it)[1] for it in premises)
        parts.append(_define(name, " → ".join([*premises, a_proof_of(goal, level)]), f"λ {names}. {proof}"))

    is_correct = f'"Cores.Session.IsCorrect" {the_init} image'
    theorem(
        "image_is_correct",
        [*rattle_is_verified, file("image"), *built("klink"), *run_of("klink", "kernel", "image")],
        is_correct,
        f'"{called("klink", "Rattle-klink-crate-proofs.File")}.is_correct_for" {{1}} {TARGET} {the_init} Wrote'
        f' {of_kernel[0]} ("Popcorn.klink" klinks_sizes) klink kernel image rattle {of_kernel[1]}'
        f" ({_theorem(theorems['kernel'])} {{0}}) ({_theorem(theorems['klink'])} {{0}}) wrote_klink wrote_kernel"
        " ran_klink_on_kernel",
    )

    refl = lambda kind, it: f'("std.Path.refl" {{0}} {kind} {it})'
    rules = f'"PopcornGames.{game}.game"'
    if game in KEPT:
        kept = f'"PopcornGames.Keeper.{KEPT[game]}"'
        rules = f'("PopcornGames.Keeper.game" {kept})'
    others = PROVED[game][1:]
    lists = _list(f"({_list(NAT)})")
    codes = _items(written[it] for it in others)
    digests = _items(digests_known[it] for it in others)
    programs = f'("PopcornWhole.Disk.these" {init_code} {codes})'
    known = f'("PopcornGames.Fair.HasDigests" {digests})'
    have_digests = refl(f"({lists})", '"std.List.Defs.[]"')
    for number, it in reversed(list(enumerate(others))):
        rest = others[number + 1 :]
        have_digests = (
            f'("PopcornWhole.Disk.and_one" {written[it]} {digests_known[it]} {_items(written[one] for one in rest)}'
            f' {_items(digests_known[one] for one in rest)} {_named(f"{it}_has_digests")} {have_digests})')
    knows = f'("PopcornWhole.Disk.init_knows" {init_code} {codes} {digests} {have_digests})'
    is_good = f'"PopcornGames.{game}.is_good"'
    for it in PROVED[game]:
        its_limits, its_main, of_it = given[it]
        its_code = f'"Popcorn.{it}.code"'
        theorem(
            f"{it}_is_right",
            [*rattle_is_verified, file("piece"), *built("ulink"), *run_of("ulink", it, "piece")],
            f'"PopcornUserCalls.Goal.IsRight" {its_limits} {its_code} {its_main} piece',
            f'"{called("ulink", "Rattle-ulink-crate-proofs.File")}.is_right_for" {{1}} {TARGET} Wrote'
            f' {of_it[0]} ("Popcorn.ulink" ulinks_sizes) ulink {it} piece rattle {of_it[1]}'
            f" ({_theorem(theorems['ulink'])} {{0}}) wrote_ulink wrote_{it} ran_ulink_on_{it}",
            level=1,
        )
        guarantee = f'"{called(it, f"Rattle-{it}-contracts")}.main-guarantee"'
        claim = f'({guarantee} {{0}} {TARGET} "RattleLinuxInputs.Inputs.no_inputs")'
        computed = "(λ events it. it) (λ status events it. it)"
        is_init = it == "init"
        numbered_in = "Keeper" if game in KEPT else "OneServer"
        number = '"PopcornUser.Game.init_one"' if is_init else f'"PopcornGames.{numbered_in}.{it}_one"'
        the_words = init_code if is_init else f'("PopcornWhole.Disk.in_words" {written[it]})'
        its_words = init_code if is_init else written[it]
        claimed = f'"PopcornWhole.Shows.PlaysAs" ({rules} {programs}) {number} {the_words}'
        # The console is the same in all games, and the driver's init knows of no other program.
        if it == "console":
            by, is_program = f'console_plays_as" {is_good} {programs}', '"Popcorn.console_is_program"'
        elif not is_init:
            by, is_program = f'plays_as" {rules} {number} {programs}', f'"Popcorn.{it}_is_program"'
        elif game == "Boxes":
            by, is_program = 'boxes_play_as"', refl(BOOL, TRUE)
            claimed = f'"PopcornWhole.Shows.KeepsApart" {init_code}'
        elif game == "Driver":
            by, is_program = f'driver_plays_as" {programs}', refl(BOOL, TRUE)
        else:
            by, is_program = f'init_plays_as" {known} {rules} {programs} {knows}', refl(BOOL, TRUE)
        theorem(
            f"{it}_plays",
            [*rattle_is_verified, *built("ulink"), *run_of("ulink", it, written[it])],
            claimed,
            f'"PopcornWhole.Shows.{by} {its_limits} {its_code} {its_main} {claim}'
            f" ({_theorem(theorems[it])} {{0}}) {refl(BOOL, FALSE)} {computed} {its_words} {is_program}"
            f' ("Popcorn.{it}_is_right" Wrote rattle {written[it]} ulinks_sizes ulink wrote_ulink {it} wrote_{it}'
            f" ran_ulink_on_{it})",
        )

    # klink made the image of the very kernel whose proof this is, with the very programs that ulink made.
    plays = [
        f'("Popcorn.{it}_plays" Wrote rattle ulinks_sizes ulink wrote_ulink {it} wrote_{it} ran_ulink_on_{it})'
        for it in PROVED[game]
    ]
    of_seen = lambda it: f'("PopcornWhole.Seen.IsFine" {it})'
    if game in KEPT:
        says, by = '"PopcornWhole.Shows.IsKept"', f'of_keeper" {kept}'
    elif game == "Driver":
        says, by = of_seen('"PopcornWhole.Shows.Anything"'), 'of_driver"'
    else:
        says, by = of_seen(f'("PopcornWhole.Shows.ShowsLines" {is_good})'), f'of_one_server" {is_good}'
    supposed = f'("PopcornWhole.Disk.IsUnforged" {codes})'
    shown = f'"Cores.Screen.ShowsOnly" {the_init} {supposed} {says} image'
    if game == "Boxes":
        shown, by = f'"Cores.Screen.ShowsRuns" {the_init} "PopcornWhole.Shows.AreApart" image', 'of_boxes"'
    theorem(
        LAST[game],
        [
            *rattle_is_verified, *built("ulink"), *[line for it in PROVED[game] for line in run_of("ulink", it, written[it])],
            file("image"), *built("klink"), *run_of("klink", "kernel", "image"),
        ],
        shown,
        f'"PopcornWhole.Shows.{by} {init_code} {" ".join(written[it] for it in others)} image'
        f' {" ".join(_named(f"{it}_is_program") for it in others)}'
        f" {' '.join(plays)}"
        ' ("Popcorn.image_is_correct" Wrote rattle image klinks_sizes klink wrote_klink kernel wrote_kernel'
        " ran_klink_on_kernel)",
    )
    return "\n".join(parts)


def bytes_shown(listing, name):
    """The bytes of a file in antt-core's listing of the theorem."""
    lists = {}
    for part, items in re.findall(rf'^"Popcorn\.{name}\.(page\d+|end)" = (.*)', listing, re.M):
        lists[part] = bytes(int(it) for it in re.findall(r"\\nat (\d+)", items))
    end = lists.pop("end", b"")
    return b"".join(lists[f"page{number}"] for number in range(len(lists))) + end
