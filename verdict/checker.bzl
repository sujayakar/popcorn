"""The source of Rattle's checker of whole programs, which also takes a kernel and a program that a process runs.

Rattle's own names Linux in the theorem that it states. This is a copy of its last step. If that is to write MIR, which only
programs without Linux here ask for, it names `../calls/src/Host.antt` instead of Linux, or `../user/host/src/Host.antt` if
the program's logic has that. For an executable, such as klink, nothing is different. AnTT checks whichever it states.
"""

_PROVER = "compiler/proving/prover"
_COMMAND = "compiler/cli/rattle"

def _cite(library, module, name):
    return 'cite("%s", "%s", "%s")' % (library, module, name)

# What it cites of Linux, and what takes its place for a kernel and for a process.
_NAMES = {
    _cite("RattleLinux", "SystemCalls", "linux_calls"): [
        _cite("KernelCalls", "Rows", "port_calls"),
        _cite("PopcornUserCalls", "Rows", "user_calls"),
    ],
} | {
    linux: [_cite(library, "Host", name) for library in ["KernelCalls", "PopcornUserHost"]]
    for linux, name in {
        _cite("RattleLinuxHost", "Host", "linux_host"): "this_machine",
        _cite("RattleLinuxHost", "Loading", "known_linux_loader"): "known_loader",
        _cite("RattleLinuxHost", "Proofs", "known_linux"): "known_machine",
        _cite("RattleLinuxInputs", "Inputs", "linux_loader"): "no_input_loader",
    }.items()
}

_GUARANTEE = '.apply(Term::global(&contracts, "main-guarantee"))'
_TABLE = '    program.unfold(ItemPath::root("RattleLinux").child("Proofs"), "call_table");\n'
_START = "    let (prover, known) = start(arguments)?;\n    let (theorems, proved, ids)"
_CHANGES = {
    "prover/src/verdict.rt": {
        _GUARANTEE: """.apply(match its_machine() {
            Its::Linux => Term::global(&contracts, "main-guarantee"),
            Its::Kernel => %s.apply(Term::global(&contracts, "main-guarantee")),
            Its::Process => %s.apply(Term::global(&contracts, "main-guarantee")),
        })""" % tuple([_cite(it, "Host", "given_nothing") for it in ["KernelCalls", "PopcornUserHost"]]),
        "impl Prover {\n": """impl Prover {
    /// The programs that it checks from now on run without Linux, as a kernel or in one of its processes.
    pub fn leave_linux(&self, for_a_process: bool) {
        let its = if for_a_process { 2 } else { 1 };
        crate::verdict::staged::ITS_MACHINE.store(its, std::sync::atomic::Ordering::Relaxed);
    }

""",
        "use crate::verdict::staged::{": "use crate::verdict::staged::{Its, its_machine, on_its_machine, ",
    },
    "prover/src/verdict/staged.rt": {
        # Linux's table is long, so its proofs are about a shorter form of it. Ours is short.
        _TABLE: "    if matches!(its_machine(), Its::Linux) {\n    " + _TABLE + "    }\n",
        "/// What a program is linked for.\n": """pub static ITS_MACHINE: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);

#[derive(Clone, Copy)]
pub enum Its {
    Linux,
    Kernel,
    Process,
}

pub fn its_machine() -> Its {
    match ITS_MACHINE.load(std::sync::atomic::Ordering::Relaxed) {
        0 => Its::Linux,
        1 => Its::Kernel,
        _ => Its::Process,
    }
}

pub fn on_its_machine(linux: Term, kernel: Term, process: Term) -> Term {
    match its_machine() {
        Its::Linux => linux,
        Its::Kernel => kernel,
        Its::Process => process,
    }
}

/// What a program is linked for.
""",
    },
    "rattle/src/proofs.rt": {
        _START: _START.replace("?;\n", """?;
    if arguments.writes_mir {
        prover.leave_linux(arguments.logic.iter().any(|it| it.starts_with("PopcornUserHost=")));
    }
""", 1),
    },
}

def _change(ctx, path, changes):
    text = ctx.read(path)
    for old, new in _NAMES.items():
        text = text.replace(old, "on_its_machine(%s, %s)" % (old, ", ".join(new)))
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
