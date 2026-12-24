"""The proofs about the boot stubs of the other cores, which are copies of those about the first one's.

Each core has a stub in memory of its own, and the stub and its proofs have the addresses there in them as numbers. So the
others have proofs of their own, whose numbers are other ones. Nothing here has to be trusted: AnTT checks a copy as it
checks the original.
"""

# There are as many as `CORES` in `../boot/boot.S` says.
_CORES = 4

# The folders. Those for the core `core` have the number `core + 1` after their names, and so have their libraries.
_FOLDERS = ["spec", "meets"]

# What is only about what the first core does for the others
_LEFT_OUT = ["spec/src/Stub/Clears", "spec/src/Stub/Messages", "spec/src/Stub/Waking", "meets/src/Handing"]

# These are the same for all cores.
_SHARED = ["alone", "model", "ring3", "session"]

def _build_file(text, number):
    for name in _SHARED:
        text = text.replace('"//%s"' % name, '"@popcorn//%s"' % name)
    for name in _FOLDERS:
        text = text.replace('"//%s"' % name, '"//%s%s"' % (name, number))
        text = text.replace('    name = "%s"' % name, '    name = "%s%s"' % (name, number))
    text = text.replace("//:boot0", "//:boot%s.bin" % number)
    return 'package(default_visibility = ["//visibility:public"])\n\n' + text

def _run(ctx, words):
    done = ctx.execute(words)
    if done.return_code:
        fail(done.stderr)
    return done.stdout

def _copy_impl(ctx):
    top = ctx.path(Label("//:MODULE.bazel")).dirname
    move = ctx.path(Label("//copies:move.pl"))
    boot = ctx.path(Label("//:boot/boot.S"))
    lends = ctx.path(Label("//copies:Lends.antt"))
    for source in _FOLDERS:
        ctx.watch_tree(top.get_child(source))
    for core in range(1, _CORES):
        number = str(core + 1)
        for source in _FOLDERS:
            folder = source + number
            _run(ctx, ["cp", "-RL", str(top.get_child(source)), folder])
            if source == "meets":
                _run(ctx, ["cp", str(lends), folder + "/src/Lends.antt"])
            _run(ctx, ["sed", "-i", 's|"../spec"|"../spec%s"|' % number, folder + "/antt-project.json"])
            for name in _LEFT_OUT:
                if name.startswith(source + "/"):
                    _run(ctx, ["rm", folder + name[len(source):] + ".antt"])
            ctx.file(folder + "/BUILD.bazel", _build_file(ctx.read(folder + "/BUILD.bazel"), number))
            found = _run(ctx, ["find", folder, "-name", "*.antt", "-o", "-name", "*.json"])
            ctx.execute(["perl", "-i", "-p", str(move)] + found.splitlines(), environment = {
                "CORE": str(core),
                "LEFT_OUT": "|".join([name.split("/")[-1] for name in _LEFT_OUT]),
            })

        region = core * 0x800000
        _run(ctx, ["as", "--64", "--defsym", "REGION=0x%x" % region, "-o", "boot.o", str(boot)])
        binary = "boot%s.bin" % number
        _run(ctx, ["ld", "-m", "elf_x86_64", "-Ttext=0x%x" % (region + 0x100000), "-e", "begin", "--oformat", "binary", "-o", binary, "boot.o"])
        for script, name in {"bytes.sh": "Bytes", "code.sh": "Code"}.items():
            text = _run(ctx, ["bash", "spec%s/%s" % (number, script), binary])
            ctx.file("spec%s/src/Stub/%s.antt" % (number, name), text)

    ctx.file("BUILD.bazel", "exports_files(glob([\"*.bin\"]))\n")

_copy = repository_rule(implementation = _copy_impl)

def _copies_impl(_ctx):
    _copy(name = "copies")

copies = module_extension(implementation = _copies_impl)
