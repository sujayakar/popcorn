"""The second core's kernel, boot stub, linker and proofs, which are a copy of the first one's.

Each core has memory of its own, and all of these have its addresses in them as numbers. So the second core has a
kernel, a stub and proofs of its own, whose numbers are other ones. Nothing here has to be trusted: AnTT and Rattle
check the copy as they check the original, and `cores/` is about what both theorems say.
"""

# The folders, and how the copies are called. These have to differ where a proof is about both.
_FOLDERS = {
    "kernel": "kernel",
    "spec": "spec2",
    "klink/building": "klink/building2",
    "klink/image": "klink/image2",
    "klink/linked": "klink/linked2",
    "klink/running": "klink/running2",
    "klink/stubs": "klink/stubs2",
}

# These are the same for both cores.
_SHARED = ["model", "ring3", "session", "calls", "os", "system", "klink/errors"]

def _build_file(text):
    for name in _SHARED:
        text = text.replace('"//%s' % name, '"@popcorn//%s' % name)
    for old, new in _FOLDERS.items():
        if old != new:
            text = text.replace('"//%s"' % old, '"//%s"' % new).replace('"//%s:' % old, '"//%s:' % new)
    for name in ["building", "linked", "running", "stubs"]:
        text = text.replace('    name = "%s"' % name, '    name = "%s2"' % name)
        text = text.replace("klink/%s2" % name + '"', "klink/%s2" % name + '"')
    text = text.replace('    name = "spec"', '    name = "spec2"')
    text = text.replace('"boot_image"', '"boot_image2"').replace(':boot_image"', ':boot_image2"')
    text = text.replace('//:boot"', '//:boot.bin"').replace("//:boot)", "//:boot.bin)")
    text = text.replace('    size = "small",', '    size = "small",\n    visibility = ["//visibility:public"],')
    text = text.replace('"//klink:__subpackages__"', '"//visibility:public"')
    return text.replace('"Microkernel"', '"Microkernel2"')

def _run(ctx, words):
    done = ctx.execute(words)
    if done.return_code:
        fail(done.stderr)
    return done.stdout

def _copy_impl(ctx):
    top = ctx.path(Label("//:MODULE.bazel")).dirname
    move = ctx.path(Label("//second:move.pl"))
    for old, new in _FOLDERS.items():
        source = top.get_child(old)
        ctx.watch_tree(source)
        if "/" in new:
            _run(ctx, ["mkdir", "-p", new.rpartition("/")[0]])
        _run(ctx, ["cp", "-RL", str(source), new])
        ctx.file(new + "/BUILD.bazel", _build_file(ctx.read(new + "/BUILD.bazel")))
        found = _run(ctx, ["find", new, "-name", "*.antt", "-o", "-name", "*.rt", "-o", "-name", "*.json"])
        _run(ctx, ["perl", "-i", "-p", str(move)] + found.splitlines())

    boot = ctx.path(Label("//:boot/boot.S"))
    _run(ctx, ["as", "--64", "--defsym", "REGION=0x800000", "--defsym", "COM=0x2f8", "-o", "boot.o", str(boot)])
    _run(ctx, ["ld", "-m", "elf_x86_64", "-Ttext=0x900000", "-e", "begin", "--oformat", "binary", "-o", "boot.bin", "boot.o"])
    for script, name in {"bytes.sh": "Bytes", "code.sh": "Code"}.items():
        text = _run(ctx, ["bash", "spec2/" + script, "boot.bin"])
        ctx.file("spec2/src/Stub/%s.antt" % name, text)

    # The tests are about a file whose bytes they have.
    _run(ctx, ["rm", "-r", "spec2/src/Tests", "spec2/src/Tests.antt"])
    _run(ctx, ["sed", "-i", "/^pub mod Tests$/d", "spec2/src/Lib.antt"])

    ctx.file("BUILD.bazel", """load("@popcorn//verdict:defs.bzl", "kernel_verdict")
load("@popcorn//klink:defs.bzl", "crates_mir")

exports_files(["boot.bin"])

kernel_verdict(
    name = "verdict",
    crate = "//kernel",
    logic = "@popcorn//calls:logic",
    visibility = ["//visibility:public"],
)

crates_mir(
    name = "unverified_mir",
    crate = "//kernel",
    visibility = ["//visibility:public"],
)
""")

_copy = repository_rule(implementation = _copy_impl)

def _second_impl(_ctx):
    _copy(name = "second")

second = module_extension(implementation = _second_impl)
