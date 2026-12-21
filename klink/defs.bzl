"""What klink reads of a kernel that isn't verified yet."""

load("@rattle//bazel:rules.bzl", "CrateInfo")

def _crates_mir_impl(ctx):
    return [DefaultInfo(files = ctx.attr.crate[CrateInfo].mir)]

crates_mir = rule(
    doc = "The MIR of a crate and of all below it, a file for each crate.",
    implementation = _crates_mir_impl,
    attrs = {"crate": attr.label(mandatory = True, providers = [CrateInfo])},
)
