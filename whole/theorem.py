"""The last step of the proof, as antt's core text: the file that klink reads, byte for byte, and the theorem about it.

Nothing here is trusted. If any of it is wrong, antt-core refuses it, or shows another theorem than the one wanted.
"""

import re

PAGE = 4096
FILE = "Rattle-klink-crate-proofs.File"
TARGET = '("RattleSpecs.ThisTarget.targeting" "RattleLanguage.Target.x86_64")'
NAT = '"Prim.Native.Nat.ℕ"'
CODE = '"RattleGuarantees.Crates.CrateCode"'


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


def _by_computing(name, kind, left, right):
    """An equation that holds because both sides compute to the same, once what reads a file is unfolded."""
    symbol = f'"Popcorn.@{{{name}}}"'
    return "\n".join([
        f'symbol {symbol} ≤ Υ "{FILE}.Reading"',
        f'"Popcorn.{name}.@unfolding" : [Υ {symbol}] → {_equal(kind, left, right)}',
        f'"Popcorn.{name}.@unfolding" = λ[Υ {symbol}]. "std.Path.refl" {{0}} ({kind}) ({right})',
        f'sealed "Popcorn.{name}" : Sub ({_equal(kind, left, right)}) [Υ {symbol} ↦ "Popcorn.{name}.@unfolding" *]\n',
    ])


def text(mir, statement):
    """`mir` is the file, and `statement` is the line of the kernel's own theorem in what `antt print` shows."""
    theorem = re.match(r'sealed ("Popcorn[^"]*\.theorem")', statement)[1]
    codes = re.findall(r'"(?:Kernel|Quoted)-[^"]*\.code"', statement)
    limits = f"(record {{max_type_depth = {_nat(int.from_bytes(mir[:4], 'little'))}}})"
    main = _nat(int.from_bytes(mir[4:12], "little"))
    body, end = mir[:-8], mir[-8:]

    # antt would nest too deep in one list of all.
    pages = [body[at : at + PAGE] for at in range(0, len(body), PAGE)]
    parts = [_define(f"page{number}", _list(NAT), _numbers(page)) for number, page in enumerate(pages)]
    whole = f'"Popcorn.page{len(pages) - 1}"'
    for number in reversed(range(len(pages) - 1)):
        whole = _append(f'"Popcorn.page{number}"', f"({whole})")
    parts.append(_define("body", _list(NAT), whole))
    parts.append(_define("end", _list(NAT), _numbers(end)))
    parts.append(_define("file", _list(NAT), _append('"Popcorn.body"', '"Popcorn.end"')))

    code = f'"RattleGenerated.Terms.nil" {{0}} {CODE}'
    for it in reversed(codes):
        code = f'"RattleGenerated.Terms.cons" {{0}} {CODE} {it} ({code})'
    parts.append(_define("code", _list(CODE), code))

    checksum = f'"{FILE}.checksum" {{0}} {TARGET} "Popcorn.body"'
    parts.append(_by_computing("has_its_checksum", _list(NAT), checksum, '"Popcorn.end"'))
    found = f'"std.Option.Option" {{0}} (("RattleLanguage.Limits.CompilationConfig" × {NAT}) × {_list(CODE)})'
    code_from = f'"{FILE}.code_from" {{0}} {TARGET} "Popcorn.body"'
    has = f'"std.Option.some" (record {{0 = record {{0 = {limits}; 1 = {main}}}; 1 = "Popcorn.code"}})'
    parts.append(_by_computing("has_the_code", found, code_from, has))

    calls = _list('"RattleDenotation.Platform.Exchange"')
    read = f'"Rattle-std-specs.System.Io.bytes_in" {_nat(0)} calls'
    written = f'"Rattle-std-specs.System.Io.bytes_out" {_nat(1)} calls'
    parts.append(_define(
        "image_is_correct",
        f'(calls : {calls}) → "Rattle-klink-specs.Linking.Exits" {_nat(0)} calls'
        f' → {_equal(_list(NAT), read, "Popcorn.file".join(chr(34) * 2))} → "Cores.Session.IsCorrect" ({written})',
        f'λ calls exits is. "{FILE}.is_correct_for" {{0}} {TARGET} calls "Popcorn.body" "Popcorn.end" {limits} {main}'
        f' "Popcorn.code" "Popcorn.has_its_checksum" "Popcorn.has_the_code" ({theorem} {{0}}) exits is',
    ))
    return "\n".join(parts)


def bytes_shown(listing):
    """The bytes of `Popcorn.file` in antt-core's listing of the theorem."""
    lists = {}
    for name, items in re.findall(r'^"Popcorn\.(page\d+|end)" = (.*)', listing, re.M):
        lists[name] = bytes(int(it) for it in re.findall(r"\\nat (\d+)", items))
    end = lists.pop("end")
    return b"".join(lists[f"page{number}"] for number in range(len(lists))) + end
