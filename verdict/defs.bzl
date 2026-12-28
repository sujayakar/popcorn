"""Checks a whole program that runs without Linux, as Rattle's verdict does for a Linux program."""

load("@rattle//bazel:logic.bzl", "LogicInfo")
load("@rattle//bazel:malloc.bzl", "MALLOC_TUNING")
load("@rattle//bazel:proofs.bzl", "ProofInfo")

_COMPILER = "@rattle//bazel:rattle"
_PREBUILT = Label("@rattle//:bootstrapped")
_CHECKER = Label("//verdict:checker")

def _by_checker_impl(_settings, _attr):
    return {_COMPILER: str(_CHECKER)}

# AnTT takes what an earlier step has checked only if the same executable wrote it. So the checker also
# proves the program's crates and the library below them.
_by_checker = transition(implementation = _by_checker_impl, inputs = [], outputs = [_COMPILER])

def _by_prebuilt_impl(_settings, _attr):
    return {_COMPILER: str(_PREBUILT)}

_by_prebuilt = transition(implementation = _by_prebuilt_impl, inputs = [], outputs = [_COMPILER])

def _checker_impl(ctx):
    output = ctx.actions.declare_file(ctx.label.name)
    ctx.actions.symlink(output = output, target_file = ctx.executable.tool, is_executable = True)
    return [DefaultInfo(executable = output, files = depset([output]))]

checker = rule(
    doc = "The checker, which the prebuilt compiler builds whoever asks for it.",
    implementation = _checker_impl,
    attrs = {"tool": attr.label(mandatory = True, executable = True, cfg = _by_prebuilt)},
    executable = True,
)

def _verdict_impl(ctx):
    logic = ctx.attr.logic[0][LogicInfo]
    crate = ctx.attr.crate[0]
    output = ctx.actions.declare_file(ctx.label.name + ".mir")
    cache = ctx.actions.declare_directory(output.basename + ".cache")
    theorems = crate[ProofInfo].theorems.to_list()

    arguments = ctx.actions.args()
    arguments.add("verdict")
    arguments.add("--crate-name", crate.label.name)
    arguments.add("--mir")
    arguments.add("--platform", ctx.attr.platform)
    arguments.add("--output", output.path)
    arguments.add("--threads", 4)
    arguments.add("--logic-hashes", logic.hashes)
    for name, root in logic.roots.items():
        arguments.add("--logic", "%s=%s" % (name, root.dirname))
    arguments.add("--checked-logic", logic.checked.path)
    arguments.add_all(theorems)

    ctx.actions.run(
        executable = ctx.executable._checker,
        arguments = [arguments],
        inputs = depset([logic.checked, logic.hashes] + theorems, transitive = [logic.sources]),
        outputs = [output, cache],
        env = MALLOC_TUNING,
        execution_requirements = {"cpu:4": "", "resources:memory:8000": ""},
        mnemonic = "ProgramVerdict",
        progress_message = "Checking the whole program %{label}",
    )
    return [DefaultInfo(files = depset([output]))]

program_verdict = rule(
    doc = "The MIR of a kernel or a user program and of all below it, once `main`'s contract is proved of it without Linux.",
    implementation = _verdict_impl,
    attrs = {
        "crate": attr.label(mandatory = True, providers = [ProofInfo], cfg = _by_checker),
        "logic": attr.label(mandatory = True, providers = [LogicInfo], cfg = _by_checker),
        "platform": attr.string(mandatory = True, doc = "The library of the logic that says what the program runs on."),
        "_checker": attr.label(default = _CHECKER, executable = True, cfg = "target"),
    },
)
