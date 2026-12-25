"""The source of Rattle's checker of whole programs, which also takes a program for a machine without Linux.

Rattle's own names Linux in the theorem that it states. This is a copy of its last step. If that is to write MIR, which only
a kernel here asks for, it names `../calls/src/Host.antt` instead of Linux. For an executable, such as klink, nothing is
different. AnTT checks whichever it states.
"""

_PROVER = "compiler/proving/prover"
_COMMAND = "compiler/cli/rattle"

def _cite(library, module, name):
    return 'cite("%s", "%s", "%s")' % (library, module, name)

# What it cites of Linux, and what takes its place for a kernel.
_NAMES = {
    _cite("RattleLinux", "SystemCalls", "linux_calls"): _cite("KernelCalls", "Rows", "port_calls"),
    _cite("RattleLinuxHost", "Host", "linux_host"): _cite("KernelCalls", "Host", "this_machine"),
    _cite("RattleLinuxHost", "Loading", "known_linux_loader"): _cite("KernelCalls", "Host", "known_loader"),
    _cite("RattleLinuxHost", "Proofs", "known_linux"): _cite("KernelCalls", "Host", "known_machine"),
    _cite("RattleLinuxInputs", "Inputs", "linux_loader"): _cite("KernelCalls", "Host", "no_input_loader"),
}

_GUARANTEE = '.apply(Term::global(&contracts, "main-guarantee"))'
_TABLE = '    program.unfold(ItemPath::root("RattleLinux").child("Proofs"), "call_table");\n'
_START = "    let (prover, known) = start(arguments)?;\n    let (theorems, proved, ids)"
_CHANGES = {
    "prover/src/verdict.rt": {
        _GUARANTEE: """.apply(if is_for_a_kernel() {
            %s.apply(Term::global(&contracts, "main-guarantee"))
        } else {
            Term::global(&contracts, "main-guarantee")
        })""" % _cite("KernelCalls", "Host", "given_nothing"),
        "impl Prover {\n": """impl Prover {
    /// The programs that it checks from now on run on a kernel's machine.
    pub fn take_kernels(&self) {
        crate::verdict::staged::FOR_A_KERNEL.store(true, std::sync::atomic::Ordering::Relaxed);
    }

""",
        "use crate::verdict::staged::{": "use crate::verdict::staged::{is_for_a_kernel, on_either, ",
    },
    "prover/src/verdict/staged.rt": {
        # Linux's table is long, so its proofs are about a shorter form of it. Ours is short.
        _TABLE: "    if !is_for_a_kernel() {\n    " + _TABLE + "    }\n",
        "/// What a program is linked for.\n": """pub static FOR_A_KERNEL: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

pub fn is_for_a_kernel() -> bool {
    FOR_A_KERNEL.load(std::sync::atomic::Ordering::Relaxed)
}

pub fn on_either(linux: Term, kernel: Term) -> Term {
    if is_for_a_kernel() { kernel } else { linux }
}

/// What a program is linked for.
""",
    },
    "rattle/src/proofs.rt": {
        _START: _START.replace("?;\n", "?;\n    if arguments.writes_mir {\n        prover.take_kernels();\n    }\n", 1),
    },
}

def _change(ctx, path, changes):
    text = ctx.read(path)
    for old, new in _NAMES.items():
        text = text.replace(old, "on_either(%s, %s)" % (old, new))
    for old, new in changes.items():
        if old not in text:
            fail("%s no longer has `%s`" % (path, old))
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
        _change(ctx, path, changes)

_source = repository_rule(implementation = _source_impl)

def _checker_impl(_ctx):
    _source(name = "checker")

checker = module_extension(implementation = _checker_impl)
