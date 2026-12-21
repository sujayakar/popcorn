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
| `verdict/` | A check of the whole program: the kernel with every Rattle function it reaches, down to the ports |
| `klink/` | The linker, in Rattle. It collects the kernel, a few machine code stubs and a runtime for bare metal |
| `klink/running/` | A proof that the kernel's code, once started, runs on the bare machine as its source says |
| `klink/linked/` | A proof that the objects make the kernel boot, once they are linked: its start code, stubs and compiled code |
| `klink/image/` | The part of the linker that makes the image of them and the boot stub, with its proof |
| `spec/` | What it means for the image to be correct, and the proofs, in AnTT |
| `third_party/rattle` | The toolchain, and its model of x86 |

## What is proved

[`Boots.antt`](spec/src/Boots.antt) states the goal, `Boots image`: from the loader's handoff on, a machine with the image never traps, never leaves what the model describes, and uses its ports only as a specification allows. If its devices answer, it does all of what the specification asks for.

- **Proved: the boot stub.** By `linked_boots` in [`Theorem.antt`](spec/src/Stub/Theorem.antt), the image boots if its kernel is correct from the state in which the stub leaves the machine. That is for every order in which the processor may run ahead, cache translations or evict them.
- **Proved: the linking.** If `boot_image::link` returns an image, then by `image_boots` in [`Boots.antt`](klink/image/lemmas/Boots.antt) that image boots, if the program is correct from the state where every item of its objects is in memory at its address, with its code relocated, and the processor is at its first instruction.
- **Proved: the kernel's source.** `bazel build //verdict` checks all the code that `main` reaches as one program, on a machine whose only system calls are the ports: it is safe, never panics, and does to its ports only what `Hello.antt` allows. That doesn't say that it finishes, which Rattle's contracts can't express here.
- **Proved: from the source to the ports.** By `is_correct` in [`Correct.antt`](klink/running/lemmas/Correct.antt), a machine that runs a compiled kernel does to its ports what the source does. [`Claimed.antt`](klink/running/lemmas/Claimed.antt) gets what that needs of the source from the check above. It assumes that the code is a correct compilation in place.
- **Proved: all of it put together.** By `kernel_boots` in [`Kernel.antt`](klink/linked/lemmas/Kernel.antt), the image that `boot_image::link` returns has `NeverStrays image`: from the loader's handoff on, the machine uses its ports only as `Hello.antt` allows. That is `Boots` without the part about finishing. The proof covers our start code, our other stubs, and how the compiled code uses them, on a machine without Linux.
- **Not proved:** what that asks of the objects, which is the record `HoldsKernel` in [`Kernel.antt`](klink/linked/specs/Kernel.antt). It says that they hold the compiler's code for the kernel's source, and our stubs. The contracts of the compiler's code generator and of `stubs/` say most of that, but no contract yet carries it through the files that klink reads.
- **Not proved:** the rest of klink. It reads the files and chooses the objects, and then writes what `boot_image::link` returns.

The kernel's ports are system calls to Rattle. The prebuilt compiler knows only Linux's, so writing a port goes by the name `fchmod` and reading one by `dup`.

`verdict/` checks the program with a copy of Rattle's own prover. The original can only check a program for Linux, so the copy has the names of Linux's calls and loader replaced by those in `calls/`. It takes about 6 minutes and 9 GB of memory, since AnTT has to check the logic and the crates again with this executable.

The linker's part rests on two promises that [our fork of Rattle](third_party/rattle) adds to the contract of the compiler's linker: that the program is in place wherever a loader puts the file, and what the file's headers are. Neither changes the linker's code, so the prebuilt compiler still works with it.

[`Handoff.antt`](spec/src/Handoff.antt) and `IsHost` in `Boots.antt` say what is assumed of the loader and the processor.
