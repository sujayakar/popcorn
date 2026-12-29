"""What there is to build of a program for popcorn's processes."""

load("//klink:defs.bzl", "crates_mir")
load("@rattle//bazel:bare.bzl", "rattle_object")
load("@rattle//bazel:rules.bzl", "rattle_library")

def user_program(name, deps = []):
    """A program whose `main` is in `src/main.rt`.

    `:verdict` is the object that Rattle writes once `main`'s contract is proved of the whole program, and `:code` what
    `ulink` makes of that.
    """
    rattle_library(
        name = name,
        logic = "//user:logic",
        root = "src/main.rt",
        deps = deps,
    )
    crates_mir(
        name = "mir",
        visibility = ["//user:__subpackages__"],
        crate = ":" + name,
    )
    rattle_object(
        name = "verdict",
        crate = ":" + name,
        logic = "//user:logic",
        platform = "PopcornUserHost",
        visibility = ["//visibility:public"],
    )
    native.genrule(
        name = "code",
        srcs = [
            ":verdict",
            # Under `tools`, Bazel would build the compiler's crates a second time.
            "//user/link:ulink",
        ],
        outs = [name + ".bin"],
        cmd = "$(location //user/link:ulink) < $(location :verdict) > $@",
        visibility = ["//visibility:public"],
    )

def digests(name, **programs):
    """A crate with a constant for each of these programs: the digests of the pages of its code."""
    native.genrule(
        name = name + "_source",
        srcs = programs.values(),
        outs = [name + ".rt", "specs/Lib.antt"],
        cmd = "python3 $(location //user:digests.py) $(OUTS) " + " ".join([
            "%s=$(location %s)" % it
            for it in programs.items()
        ]),
        tools = ["//user:digests.py"],
    )
    rattle_library(
        name = name,
        srcs = [name + ".rt"],
        logic = "//user:logic",
        # Those in this package are of its program.
        proofs = [],
        root = name + ".rt",
        specs = ["specs/Lib.antt"],
        visibility = ["//visibility:public"],
    )
