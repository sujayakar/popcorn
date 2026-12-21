"""The source of Rattle's checker of whole programs, for a machine without Linux.

Rattle's own names Linux in the theorem that it states. This is a copy of its last step that names
`../calls/src/Host.antt` instead. Nothing else is different, and AnTT checks what it states.
"""

_PROVER = "compiler/proving/prover"
_COMMAND = "compiler/cli/rattle"

def _cite(library, module, name):
    return 'cite("%s", "%s", "%s")' % (library, module, name)

# What it cites of Linux, and what takes its place.
_NAMES = {
    _cite("RattleLinux", "SystemCalls", "linux_calls"): _cite("KernelCalls", "Rows", "port_calls"),
    _cite("RattleLinuxHost", "Host", "linux_host"): _cite("KernelCalls", "Host", "this_machine"),
    _cite("RattleLinuxHost", "Loading", "known_linux_loader"): _cite("KernelCalls", "Host", "known_loader"),
    _cite("RattleLinuxHost", "Proofs", "known_linux"): _cite("KernelCalls", "Host", "known_machine"),
    _cite("RattleLinuxInputs", "Inputs", "linux_loader"): _cite("KernelCalls", "Host", "no_input_loader"),
}

_GUARANTEE = '.apply(Term::global(&contracts, "main-guarantee"))'
_CHANGES = {
    "src/verdict.rt": {
        _GUARANTEE: ".apply(%s%s)" % (_cite("KernelCalls", "Host", "given_nothing"), _GUARANTEE),
    },
    "src/verdict/staged.rt": {
        # Linux's table is long, so its proofs are about a shorter form of it. Ours is short.
        '    program.unfold(ItemPath::root("RattleLinux").child("Proofs"), "call_table");\n': "",
    },
}

def _change(ctx, path, changes):
    text = ctx.read(path)
    for old, new in changes.items():
        if old not in text:
            fail("%s no longer has `%s`" % (path, old))
        text = text.replace(old, new)
    for old, new in _NAMES.items():
        text = text.replace(old, new)
    ctx.file(path, text)

def _copy(ctx, rattle, package, kind, name, more = ""):
    """Copies a crate, which isn't proved here, and gives it the original's dependencies."""
    source = rattle.get_child(package)
    ctx.watch_tree(source)
    done = ctx.execute(["cp", "-RL", str(source), name])
    if done.return_code:
        fail(done.stderr)

    text = ctx.read(name + "/BUILD.bazel")
    start = text.find("    deps = [")
    deps = text[start:text.find("    ],\n", start)]
    if start < 0 or not deps:
        fail("can't find the dependencies in %s" % source)
    deps = deps.replace('"//%s"' % _PROVER, "OWN").replace('"//', '"@rattle//').replace("OWN", '"//prover"')
    ctx.file(name + "/BUILD.bazel", """load("@rattle//bazel:rules.bzl", "%s")

%s(
    name = "%s",
%s    const_eval = True,
    logic = "@rattle//compiler:logic",
    proved = False,
    threads = 8,
    visibility = ["//visibility:public"],
%s    ],
)
""" % (kind, kind, name, more, deps))

def _source_impl(ctx):
    rattle = ctx.path(Label("@rattle//:MODULE.bazel")).dirname
    _copy(ctx, rattle, _PROVER, "rattle_library", "prover")
    _copy(ctx, rattle, _COMMAND, "rattle_binary", "rattle", "    cc_deps = [],\n")
    for path, changes in _CHANGES.items():
        _change(ctx, "prover/" + path, changes)

_source = repository_rule(implementation = _source_impl)

def _checker_impl(_ctx):
    _source(name = "checker")

checker = module_extension(implementation = _checker_impl)
