"""The last step of the proof, as antt's core text: the MIR of our two programs, byte for byte, the code of the two linkers,
and the theorems about what those write. They have one premise about Rattle, `RattleIsVerified` in
`../toolchain/specs/Builds.antt`. The others only say what was done: which files Rattle wrote, and what the linkers' runs
read and wrote.

Nothing here is trusted. If any of it is wrong, antt-core refuses it, or shows another theorem than the one wanted.
"""

import re
import sys

PAGE = 4096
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
    for it in reversed(re.findall(r'"(?:Kernel|Worker|Linker|Quoted)-[^"]*\.code"', statement)):
        code = f'"RattleGenerated.Terms.cons" {{0}} {CODE} {it} ({code})'
    return code


def _file(name, mir, statement, contents):
    """The file of MIR `name`, whose bytes are `mir`, and what it has. `statement` is the line of the theorem about that program
    in what `antt print` shows."""
    limits = _limits(int.from_bytes(mir[:4], "little"))
    main = _nat(int.from_bytes(mir[4:12], "little"))
    body, end = mir[:-8], mir[-8:]

    # antt would nest too deep in one list of all.
    pages = [body[at : at + PAGE] for at in range(0, len(body), PAGE)]
    parts = [_define(f"{name}.page{number}", _list(NAT), _numbers(page)) for number, page in enumerate(pages)]
    whole = f'"Popcorn.{name}.page{len(pages) - 1}"'
    for number in reversed(range(len(pages) - 1)):
        whole = _append(f'"Popcorn.{name}.page{number}"', f"({whole})")
    parts.append(_define(f"{name}.body", _list(NAT), whole))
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


def text(theorems, kernel, worker, called):
    """`theorems` has the line of the theorem about each program, and `kernel` and `worker` are their files. `called` has the
    names of modules in the check of one program, as they are here."""
    parts, limits, main, of_kernel = _file("kernel", kernel, theorems["kernel"], called("klink", CONTENTS))
    more, its_limits, its_main, of_worker = _file("worker", worker, theorems["worker"], called("ulink", CONTENTS))
    parts += more

    # Both linkers' theorems have to be about the same assumption, and the same runs.
    builds, runs = "Rattle-toolchain-specs.Builds", "Rattle-toolchain-specs.Runs"
    for it in [builds, runs]:
        if not called("klink", it) == called("ulink", it) == it:
            sys.exit(f"there are two of {it}")
    parts += [_linker(it, theorems[it], f'"{builds}.Code"') for it in ["klink", "ulink"]]

    compiled = f'"{called("kernel", "Rattle-compiled-specs")}.the_worker"'
    parts.append(_define("worker.words", _list(NAT), f"{compiled}.code"))
    written = '("PopcornWhole.Spelled.as_bytes" "Popcorn.worker.words")'
    in_code = '"Popcorn.worker.code"'

    file = lambda it: f"({it} : {_list(NAT)})"
    executable = lambda it: f'("{builds}.executable" ({_named(it)} {it}s_sizes))'
    an_object = lambda it: f'("{builds}.object" {_named(f"{it}.file")})'
    ran = lambda it, *files: f'"{runs}.Ran" ({_named(it)} {it}s_sizes) {" ".join(files)}'
    a_proof_of = lambda it, level: f'"Prim.∥◌∥₁" {{{level}}} ({it})'
    rattle_is_verified = [
        f'(Wrote : "{builds}.Build" → {_list(NAT)} → Type 0)',
        f'(rattle : "{builds}.RattleIsVerified" Wrote)',
    ]

    def runs_of(linker, program, output):
        """That a linker, as Rattle wrote it, has read the object that Rattle wrote for a program, and what it wrote."""
        return [
            f'({linker}s_sizes : "RattleBehavior.Budget.RuntimeConfig")',
            file(linker), f"(wrote_{linker} : Wrote {executable(linker)} {linker})",
            file(program), f"(wrote_{program} : Wrote {an_object(program)} {program})",
            f"(ran_{linker} : {ran(linker, linker, program, output)})",
        ]

    def theorem(name, premises, goal, proof, level=0):
        names = " ".join(re.match(r"\((\w+) :", it)[1] for it in premises)
        parts.append(_define(name, " → ".join([*premises, a_proof_of(goal, level)]), f"λ {names}. {proof}"))

    is_correct = f'"Cores.Session.IsCorrect" {compiled} image'
    theorem(
        "image_is_correct",
        [*rattle_is_verified, file("image"), *runs_of("klink", "kernel", "image")],
        is_correct,
        f'"{called("klink", "Rattle-klink-crate-proofs.File")}.is_correct_for" {{1}} {TARGET} {compiled} Wrote'
        f' {of_kernel[0]} ("Popcorn.klink" klinks_sizes) klink kernel image rattle {of_kernel[1]}'
        f" ({_theorem(theorems['kernel'])} {{0}}) ({_theorem(theorems['klink'])} {{0}}) wrote_klink wrote_kernel ran_klink",
    )

    theorem(
        "worker_is_right",
        [*rattle_is_verified, file("piece"), *runs_of("ulink", "worker", "piece")],
        f'"PopcornUserCalls.Goal.IsRight" {its_limits} {in_code} {its_main} piece',
        f'"{called("ulink", "Rattle-ulink-crate-proofs.File")}.is_right_for" {{1}} {TARGET} Wrote'
        f' {of_worker[0]} ("Popcorn.ulink" ulinks_sizes) ulink worker piece rattle {of_worker[1]}'
        f" ({_theorem(theorems['ulink'])} {{0}}) wrote_ulink wrote_worker ran_ulink",
        level=1,
    )

    guarantee = f'"{called("worker", "Rattle-worker-contracts")}.main-guarantee"'
    claim = f'({guarantee} {{0}} {TARGET} "RattleLinuxInputs.Inputs.no_inputs")'
    refl = lambda kind, it: f'("std.Path.refl" {{0}} {kind} {it})'
    # klink made the image of the very kernel whose proof this is, with the very worker that ulink made.
    theorem(
        "never_shows_odd",
        [*rattle_is_verified, *runs_of("ulink", "worker", written), file("image"), *runs_of("klink", "kernel", "image")],
        f'"Cores.Screen.NeverShowsOdd" {compiled} image',
        f'"PopcornWhole.Shows.all_of_it" {its_limits} {in_code} {its_main} {claim}'
        f" ({_theorem(theorems['worker'])} {{0}}) {refl(BOOL, FALSE)} (λ events it. it)"
        f' "Popcorn.worker.words" image {refl(BOOL, TRUE)}'
        f' ("Popcorn.worker_is_right" Wrote rattle {written} ulinks_sizes ulink wrote_ulink worker wrote_worker ran_ulink)'
        ' ("Popcorn.image_is_correct" Wrote rattle image klinks_sizes klink wrote_klink kernel wrote_kernel ran_klink)',
    )
    return "\n".join(parts)


def bytes_shown(listing, name):
    """The bytes of a file in antt-core's listing of the theorem."""
    lists = {}
    for part, items in re.findall(rf'^"Popcorn\.{name}\.(page\d+|end)" = (.*)', listing, re.M):
        lists[part] = bytes(int(it) for it in re.findall(r"\\nat (\d+)", items))
    end = lists.pop("end")
    return b"".join(lists[f"page{number}"] for number in range(len(lists))) + end
