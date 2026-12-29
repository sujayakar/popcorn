"""Has antt-core check again all the proofs that the theorem about our boot image rests on."""

load("@rattle//bazel:logic.bzl", "LogicInfo")

CachesInfo = provider(
    doc = "What the checker left as it proved a program.",
    fields = {"caches": "A depset of folders of checked modules."},
)

_BELOW = ["crate", "deps", "logic"]

def _caches_impl(target, ctx):
    own = [
        file
        for action in target.actions
        for file in action.outputs.to_list()
        if file.is_directory and file.basename.endswith(".cache")
    ]
    if LogicInfo in target and target[LogicInfo].checked:
        own.append(target[LogicInfo].checked)

    below = []
    for name in _BELOW:
        its = getattr(ctx.rule.attr, name, None) or []
        for it in its if type(its) == "list" else [its]:
            if type(it) == "Target" and CachesInfo in it:
                below.append(it[CachesInfo].caches)
    return [CachesInfo(caches = depset(own, transitive = below))]

_caches = aspect(
    implementation = _caches_impl,
    attr_aspects = _BELOW,
)

def _image_theorem_impl(ctx):
    output = ctx.actions.declare_file(ctx.label.name + ".txt")
    # In the order that the script wants.
    caches = {
        "--klink": ctx.attr.klink[CachesInfo].caches,
        "--shows": depset([ctx.attr.shows[LogicInfo].checked]),
        "--kernel": ctx.attr.kernel[CachesInfo].caches,
        "--init": ctx.attr.init[CachesInfo].caches,
    }
    programs = {"kernel": ctx.attr.kernel, "init": ctx.attr.init}
    for program, name in ctx.attr.checked.items():
        programs[name] = program
        caches["--" + name] = program[CachesInfo].caches
    caches["--ulink"] = ctx.attr.ulink[CachesInfo].caches

    # What is proved is the MIR of each, and what is loaded is their code.
    files = ["%s.mir=%s" % (name, file.path) for name, it in programs.items() for file in it[OutputGroupInfo].mir.to_list()]
    files += ["%s.code=%s" % (name, it.files.to_list()[0].path) for it, name in ctx.attr.code.items()]
    inputs = [it[OutputGroupInfo].mir for it in programs.values()] + [it.files for it in ctx.attr.code]

    arguments = ctx.actions.args()
    arguments.add_all([ctx.file._script, ctx.executable._antt, ctx.executable._antt_core, ctx.attr.game, output])
    arguments.add("--files")
    arguments.add_all(files)
    for name, its in caches.items():
        arguments.add_all(name, its, expand_directories = False)
    ctx.actions.run(
        executable = "python3",
        arguments = [arguments],
        inputs = depset([ctx.file._script, ctx.file._theorem], transitive = inputs + caches.values()),
        tools = [ctx.executable._antt, ctx.executable._antt_core],
        outputs = [output],
        execution_requirements = {"cpu:4": "", "resources:memory:11000": ""},
        mnemonic = "ImageTheorem",
        progress_message = "Checking all proofs again for %{label}",
        use_default_shell_env = True,
    )
    return [DefaultInfo(files = depset([output]))]

image_theorem = rule(
    doc = "The theorem about the image that klink makes of our kernel, with init from ulink in it, as antt-core prints it.",
    implementation = _image_theorem_impl,
    attrs = {
        "checked": attr.label_keyed_string_dict(
            doc = "The rattle_object of each program that init only runs if it has the right digests.",
            aspects = [_caches],
        ),
        "code": attr.label_keyed_string_dict(doc = "What ulink makes of those.", allow_files = True),
        "game": attr.string(mandatory = True, doc = "The module of `//user/games` that has the game's rules."),
        "init": attr.label(mandatory = True, doc = "Its rattle_object.", aspects = [_caches]),
        "kernel": attr.label(mandatory = True, doc = "Its rattle_object.", aspects = [_caches]),
        "klink": attr.label(mandatory = True, aspects = [_caches]),
        "shows": attr.label(mandatory = True, providers = [LogicInfo]),
        "ulink": attr.label(mandatory = True, aspects = [_caches]),
        "_antt": attr.label(default = "@rattle//bazel:antt", executable = True, cfg = "target"),
        "_antt_core": attr.label(default = "@rattle//bazel:antt_core", executable = True, cfg = "target"),
        "_script": attr.label(default = ":recheck.py", allow_single_file = True),
        "_theorem": attr.label(default = ":theorem.py", allow_single_file = True),
    },
)
