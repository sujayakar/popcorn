"""The last step of the proof, as antt's core text: the two files that the linkers read, byte for byte, and the theorems
about them.

Nothing here is trusted. If any of it is wrong, antt-core refuses it, or shows another theorem than the one wanted.
"""

import re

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


def _file(name, mir, statement, contents):
    """The file `name`, whose bytes are `mir`, and what it has. `statement` is the line of the theorem about that program
    in what `antt print` shows."""
    codes = re.findall(r'"(?:Kernel|Worker|Quoted)-[^"]*\.code"', statement)
    limits = f"(record {{max_type_depth = {_nat(int.from_bytes(mir[:4], 'little'))}}})"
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

    code = f'"RattleGenerated.Terms.nil" {{0}} {CODE}'
    for it in reversed(codes):
        code = f'"RattleGenerated.Terms.cons" {{0}} {CODE} {it} ({code})'
    parts.append(_define(f"{name}.code", _list(CODE), code))

    checksum = f'"{contents}.checksum" "Popcorn.{name}.body"'
    parts.append(_by_computing(f"{name}.has_its_checksum", _list(NAT), checksum, f'"Popcorn.{name}.end"', contents))
    found = f'"std.Option.Option" {{0}} (("RattleLanguage.Limits.CompilationConfig" × {NAT}) × {_list(CODE)})'
    code_from = f'"{contents}.code_from" "Popcorn.{name}.body"'
    has = f'"std.Option.some" (record {{0 = record {{0 = {limits}; 1 = {main}}}; 1 = "Popcorn.{name}.code"}})'
    parts.append(_by_computing(f"{name}.has_the_code", found, code_from, has, contents))
    given = f'"Popcorn.{name}.body" "Popcorn.{name}.end" {limits} {main} "Popcorn.{name}.code"'
    return parts, limits, main, f'{given} "Popcorn.{name}.has_its_checksum" "Popcorn.{name}.has_the_code"'


def _theorem(statement):
    return re.match(r'sealed ("[^"]*\.theorem")', statement)[1]


def text(kernel, worker, called):
    """`kernel` and `worker` are each a file and the theorem about it. `called` has the names of modules in the check of
    one program, as they are here."""
    parts, limits, main, of_kernel = _file("kernel", *kernel, called("klink", CONTENTS))
    more, its_limits, its_main, of_worker = _file("worker", *worker, called("ulink", CONTENTS))
    parts += more

    calls = _list('"RattleDenotation.Platform.Exchange"')
    compiled = f'"{called("kernel", "Rattle-compiled-specs")}.the_worker"'
    parts.append(_define("worker.words", _list(NAT), f"{compiled}.code"))

    def run(linker):
        """That a linker has read a file and exited with 0, and what it wrote."""
        io, linking = called(linker, "Rattle-std-specs.System.Io"), called(linker, f"Rattle-{linker}-specs.Linking")
        return f'"{linking}.Exits" {_nat(0)}', f'"{io}.bytes_in" {_nat(0)}', f'"{io}.bytes_out" {_nat(1)}'

    exits, reads, writes = run("klink")
    file = f'"{called("klink", "Rattle-klink-crate-proofs.File")}.is_correct_for"'
    parts.append(_define(
        "image_is_correct",
        f'(calls : {calls}) → {exits} calls → {_equal(_list(NAT), f"{reads} calls", _named("kernel.file"))}'
        f' → "Cores.Session.IsCorrect" {compiled} ({writes} calls)',
        f"λ calls exits is. {file} {{0}} {TARGET} {compiled} calls {of_kernel} ({_theorem(kernel[1])} {{0}}) exits is",
    ))

    exits, reads, writes = run("ulink")
    file = f'"{called("ulink", "Rattle-ulink-crate-proofs.File")}.is_right_for"'
    in_code = '"Popcorn.worker.code"'
    right = f'"PopcornUserCalls.Goal.IsRight" {its_limits} {in_code} {its_main}'
    parts.append(_define(
        "worker_is_right",
        f'(calls : {calls}) → {exits} calls → {_equal(_list(NAT), f"{reads} calls", _named("worker.file"))}'
        f" → {right} ({writes} calls)",
        f"λ calls exits is. {file} {{1}} {TARGET} calls {of_worker} exits is",
    ))

    ulinks, (ran, read, wrote) = "(links : " + calls + ")", run("ulink")
    klinks, (runs, reads, writes) = "(joins : " + calls + ")", run("klink")
    guarantee = f'"{called("worker", "Rattle-worker-contracts")}.main-guarantee"'
    claim = f'({guarantee} {{0}} {TARGET} ("RattleLinuxHost.Loading.no_inputs" {{0}}))'
    bytes_are = '"PopcornWhole.Spelled.as_bytes" "Popcorn.worker.words"'
    refl = lambda kind, it: f'("std.Path.refl" {{0}} {kind} {it})'
    # klink made the image of the very kernel whose proof this is, with the very worker that ulink made.
    parts.append(_define(
        "never_shows_odd",
        f"{ulinks} → {ran} links"
        f' → {_equal(_list(NAT), f"{read} links", _named("worker.file"))}'
        f" → {_equal(_list(NAT), f'{wrote} links', bytes_are)}"
        f" → {klinks} → {runs} joins"
        f' → {_equal(_list(NAT), f"{reads} joins", _named("kernel.file"))}'
        f' → "Cores.Screen.NeverShowsOdd" {compiled} ({writes} joins)',
        'λ links ran read wrote joins runs reads. "PopcornWhole.Shows.all_of_it"'
        f" {its_limits} {in_code} {its_main} {claim}"
        f' ({_theorem(worker[1])} {{0}}) {refl(BOOL, FALSE)} (λ events it. it) "Popcorn.worker.words" ({wrote} links)'
        f' ({writes} joins) {refl(BOOL, TRUE)} wrote ("Popcorn.worker_is_right" links ran read)'
        f' ("Popcorn.image_is_correct" joins runs reads)',
    ))
    return "\n".join(parts)


def bytes_shown(listing, name):
    """The bytes of a file in antt-core's listing of the theorem."""
    lists = {}
    for part, items in re.findall(rf'^"Popcorn\.{name}\.(page\d+|end)" = (.*)', listing, re.M):
        lists[part] = bytes(int(it) for it in re.findall(r"\\nat (\d+)", items))
    end = lists.pop("end")
    return b"".join(lists[f"page{number}"] for number in range(len(lists))) + end
