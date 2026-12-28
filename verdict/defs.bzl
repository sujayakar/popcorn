"""Rattle's compiler, as the submodule has it."""

_COMPILER = "@rattle//bazel:rattle"
_PREBUILT = Label("@rattle//:bootstrapped")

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
