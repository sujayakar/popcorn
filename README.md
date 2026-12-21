# Popcorn

A microkernel in [Rattle](https://github.com/sujayakar/rattle), to be proved correct down to the bytes of its boot image. So far it prints a line and stops.

## Running it

This needs x86-64 Linux with AVX2, 16 GiB of memory, gcc, QEMU, and [Bazelisk](https://bazel.build/install/bazelisk) installed as `bazel`.

```sh
./setup.sh         # get Rattle and its prebuilt compiler
./run.sh           # build the image, and boot it in QEMU
bazel build //...  # check our proofs
bazel test //...   # check that they are about the boot stub that is built
bazel test //klink/image:linker_proofs  # check the proofs of the compiler's linker
```

The first build also builds Rattle's proof checker and linker, which takes about 10 minutes on 4 cores.

## Parts

| | |
|---|---|
| `boot/` | The boot stub: from a Multiboot loader's 32-bit entry to 64-bit code |
| `kernel/` | The kernel, as a Rattle library. Building it proves that it has no undefined behavior, never panics, and uses the machine's ports only to do what [`Hello.antt`](spec/src/Hello.antt) asks |
| `os/` | Reading and writing ports, which take the place of system calls |
| `calls/` | What the ports do, as Rattle's logic describes system calls |
| `klink/` | The linker, in Rattle. It collects the kernel, a few machine code stubs and a runtime for bare metal |
| `klink/running/` | The start of a proof that the kernel's code runs on the bare machine as its source says |
| `klink/image/` | The part of the linker that makes the image of them and the boot stub, with its proof |
| `spec/` | What it means for the image to be correct, and the proofs, in AnTT |
| `third_party/rattle` | The toolchain, and its model of x86 |

## What is proved

[`Boots.antt`](spec/src/Boots.antt) states the goal, `Boots image`: from the loader's handoff on, a machine with the image never traps, never leaves what the model describes, and uses its ports only as a specification allows. If its devices answer, it does all of what the specification asks for.

- **Proved: the boot stub.** By `linked_boots` in [`Theorem.antt`](spec/src/Stub/Theorem.antt), the image boots if its kernel is correct from the state in which the stub leaves the machine. That is for every order in which the processor may run ahead, cache translations or evict them.
- **Proved: the linking.** If `boot_image::link` returns an image, then by `image_boots` in [`Boots.antt`](klink/image/lemmas/Boots.antt) that image boots, if the program is correct from the state where every item of its objects is in memory at its address, with its code relocated, and the processor is at its first instruction.
- **Proved: what the kernel asks of its ports**, as Rattle's contracts on its source state it. They cover what it asks for, but not that it finishes.
- **Not proved:** that the program is correct from there. This includes our machine code stubs, our runtime, and that compiled code behaves as its source says on a machine without Linux.
- **Not proved:** the rest of klink. It reads the files and chooses the objects, and then writes what `boot_image::link` returns.

The kernel's ports are system calls to Rattle. The prebuilt compiler knows only Linux's, so writing a port goes by the name `fchmod` and reading one by `dup`.

The linker's part rests on two promises that [our fork of Rattle](third_party/rattle) adds to the contract of the compiler's linker: that the program is in place wherever a loader puts the file, and what the file's headers are. Neither changes the linker's code, so the prebuilt compiler still works with it.

[`Handoff.antt`](spec/src/Handoff.antt) and `IsHost` in `Boots.antt` say what is assumed of the loader and the processor.
