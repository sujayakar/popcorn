# Microkernel

A microkernel in [Rattle](https://github.com/sujayakar/rattle), to be proved correct down to the bytes of its boot image. So far it prints a line and stops.

## Running it

This needs x86-64 Linux with AVX2, 16 GiB of memory, gcc, QEMU, and [Bazelisk](https://bazel.build/install/bazelisk) installed as `bazel`.

```sh
./setup.sh                    # get Rattle and its prebuilt compiler
./run.sh                      # build the image, and boot it in QEMU
bazel build //spec            # check the proofs about the image
bazel test //spec:bytes_test  # check that they are about the boot stub that is built
```

The first build also builds Rattle's proof checker and linker, which takes about 10 minutes on 4 cores.

## Parts

| | |
|---|---|
| `boot/` | The boot stub: from a Multiboot loader's 32-bit entry to 64-bit code |
| `kernel/` | The kernel, as a Rattle library. Building it proves that it has no undefined behavior and never panics |
| `klink/` | The linker, in Rattle. It puts together the kernel, a few machine code stubs, a runtime for bare metal, and the boot stub |
| `spec/` | What it means for the image to be correct, and the proofs, in AnTT |
| `third_party/rattle` | The toolchain, and its model of x86 |

## What is proved

[`Boots.antt`](spec/src/Boots.antt) states the goal, `Boots image`: from the loader's handoff on, a machine with the image never traps, never leaves what the model describes, and uses its ports only as a specification allows. If its devices answer, it does all of what the specification asks for.

- **Proved:** the boot stub. By `linked_boots` in [`Theorem.antt`](spec/src/Stub/Theorem.antt), the image boots if its kernel is correct from the state in which the stub leaves the machine. That is for every order in which the processor may run ahead, cache translations or evict them.
- **Not proved:** that the kernel is correct from there, and that klink writes the image that `linked_boots` is about.

[`Handoff.antt`](spec/src/Handoff.antt) and `IsHost` in `Boots.antt` say what is assumed of the loader and the processor.
