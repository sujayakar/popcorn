# Popcorn

A microkernel in [Rattle](https://github.com/sujayakar/rattle), to be proved correct down to the bytes of its boot image. So far it prints a line and stops.

## Running it

This needs x86-64 Linux with AVX2, 16 GiB of memory, gcc, QEMU, and [Bazelisk](https://bazel.build/install/bazelisk) installed as `bazel`.

```sh
./setup.sh         # get Rattle and its prebuilt compiler
./run.sh           # verify the kernel, build its image, and boot that in QEMU
./run.sh --unverified  # the same without the wait for the proofs
bazel build //...  # check our proofs
bazel test //...   # check that they are about the boot stub that is built
bazel test //klink/image:linker_proofs  # check the proofs of the compiler's linker
```

The first build also builds Rattle's proof checker and linker, and checks the logic that the proofs are in. That takes far longer than any later build. If it runs out of memory, add `--jobs=2` to `bazel`.

## Parts

| | |
|---|---|
| `boot/` | The boot stub: from a Multiboot loader's 32-bit entry to 64-bit code |
| `kernel/` | The kernel, as a Rattle library. Building it proves that it has no undefined behavior, never panics, and uses the machine's ports only to do what [`Hello.antt`](spec/src/Hello.antt) asks |
| `os/` | Reading and writing ports, which take the place of system calls |
| `calls/` | What the ports do, as Rattle's logic describes system calls |
| `verdict/` | A check of the whole program: the kernel with every Rattle function it reaches, down to the ports |
| `klink/` | The linker, in Rattle: from the verified code of the kernel to its boot image |
| `klink/building/` | All that klink does between reading and writing files: it compiles the kernel, adds what that calls, and links. Its contract is the theorem about the image |
| `klink/running/` | A proof that the kernel's code, once started, runs on the bare machine as its source says |
| `klink/linked/` | A proof that the objects make the kernel boot, once they are linked: its start code, stubs and compiled code |
| `klink/stubs/` | The start code and the other machine code that a kernel needs, proved to be the instructions that `running/` and `linked/` are about |
| `klink/image/` | The part of the linker that makes the image of them and the boot stub, with its proof |
| `spec/` | What it means for the image to be correct, and the proofs, in AnTT |
| `model/` | The microkernel to come, as its processes will see it, and what it keeps apart. The kernel doesn't do any of this yet |
| `system/` | The first of the microkernel's own code: its processes, channels and pages, and all system calls |
| `third_party/rattle` | The toolchain, and its model of x86 |

## What is proved

[`Boots.antt`](spec/src/Boots.antt) states the goal, `Boots image`: from the loader's handoff on, a machine with the image never traps, never leaves what the model describes, and uses its ports only as a specification allows. If its devices answer, it does all of what the specification asks for.

- **Proved: the boot stub.** By `linked_boots` in [`Theorem.antt`](spec/src/Stub/Theorem.antt), the image boots if its kernel is correct from the state in which the stub leaves the machine. That is for every order in which the processor may run ahead, cache translations or evict them.
- **Proved: the linking.** If `boot_image::link` returns an image, then by `image_boots` in [`Boots.antt`](klink/image/lemmas/Boots.antt) that image boots, if the program is correct from the state where every item of its objects is in memory at its address, with its code relocated, and the processor is at its first instruction.
- **Proved: the kernel's source.** `bazel build //verdict` checks all the code that `main` reaches as one program, on a machine whose only system calls are the ports: it is safe, never panics, and does to its ports only what `Hello.antt` allows. That doesn't say that it finishes, which Rattle's contracts can't express here.
- **Proved: from the source to the ports.** By `is_correct` in [`Correct.antt`](klink/running/lemmas/Correct.antt), a machine that runs a compiled kernel does to its ports what the source does. [`Claimed.antt`](klink/running/lemmas/Claimed.antt) gets what that needs of the source from the check above. It assumes that the code is a correct compilation in place.
- **Proved: all of it put together.** By `kernel_boots` in [`Kernel.antt`](klink/linked/lemmas/Kernel.antt), the image that `boot_image::link` returns has `NeverStrays image`: from the loader's handoff on, the machine uses its ports only as `Hello.antt` allows. That is `Boots` without the part about finishing. The proof covers our start code, our other stubs, and how the compiled code uses them, on a machine without Linux.
- **Proved: from the verified code to the image.** The contract of `building::build` in [`klink/building`](klink/building/src/lib.rt) is that the image it returns `Boots` the kernel, as [`Building.antt`](klink/building/specs/Building.antt) has it: if the boot stub is ours, and the code it was given is verified as `bazel build //verdict` does, then `NeverStrays image`. So nothing that the compiler or the linker does on the way has to be trusted.
- **Not proved:** the few lines of klink's `main` that read the two files and write what `build` returns. Bazel gives it the file that `//verdict` writes, and a test compares the boot stub's bytes with the proved ones.
- **Not proved:** that the kernel ever finishes, which is the rest of `Boots`.

The kernel's ports are system calls to Rattle. The prebuilt compiler knows only Linux's, so writing a port goes by the name `fchmod` and reading one by `dup`.

`verdict/` checks the program with a copy of Rattle's own prover. The original can only check a program for Linux, so the copy has the names of Linux's calls and loader replaced by those in `calls/`. It takes about 6 minutes and 9 GB of memory, since AnTT has to check the logic and the crates again with this executable.

The linker's part rests on two promises that [our fork of Rattle](third_party/rattle) adds to the contract of the compiler's linker: that the program is in place wherever a loader puts the file, and what the file's headers are. Neither changes the linker's code, so the prebuilt compiler still works with it.

[`Handoff.antt`](spec/src/Handoff.antt) and `IsHost` in `Boots.antt` say what is assumed of the loader and the processor.

## The microkernel to come

[`System.antt`](model/src/System.antt) is a model of the system calls: processes with their own pages, which make other processes and channels as they run, and pass messages to each other. A message can carry the right to send on another channel. The right to receive can't be sent, only given to a new process, so there is always a process that can receive what is on its way. The plan is to have the whole kernel do what the model says, and to prove programs against the model.

These theorems, in [`Theorems.antt`](model/src/Theorems.antt), are proved of the model, for every program and every order in which several cores may run them:

- **`cut_off`**: if no channel leads from some processes to the others, then those inside go through the same states whether the others run or not, and whatever the others hold. So the others can't harm them, and they can't find out anything about the others.
- **`as_if_alone`**: a new process that got no channel from its maker, with all that comes of it, does what it would do if it were the only process there is.
- **`never_runs_out`**: the kernel needs no more memory than it had at the start, whatever processes and channels come and go. The first process is given all pages and slots there are. All pages in use never come to more than that, and nor do all processes and channels.
- **`nothing_is_lost`**: whatever the processes do and however they end, once the first process has taken back all its children, it has every page again that there was at the start. Once it holds no channel either, it has every slot.
- **`ends_are_once`**: an end of a channel is never copied and never lost. It is always in exactly one place: some process has it, or it is on its way in a message, or it is closed.
- **`can_be_forgotten`**: once a process has ended and its maker has taken back what it had, it never does anything again. So the kernel can use its slot for another.
- **`promises_hold`**: programs that are each proved on their own add up. One says what may be sent on each channel and proves of each program that it only sends that, supposing that it only receives that. Then it is so of the whole system, always.
- **`beside_any_code`**: that still holds next to programs that nothing is known about, as long as they never get an end of a channel about which something was promised.

[`Programs.antt`](model/src/Programs.antt) uses the last one for programs of a [tiny machine](model/src/Tiny.antt), which has 16 registers and 16 instructions. The first program starts an attacker and a worker. The worker doubles whatever the attacker sends it, and sends that on to the first program, which writes it down. By `only_even`, there are never any but even numbers in the first program's pages, whatever code the attacker runs. The two proofs have a line for each instruction, and nothing is known about the attacker but that it is a list of instructions.

`cut_off` and `as_if_alone` say nothing about time, so a program may still learn something from how long it waits.

[`system/`](system/src/lib.rt) has the first code of the microkernel: a store of 64 processes, 64 channels and 256 pages, in fixed memory, and all of the system calls. Each call is verified against its specification in [`Store.antt`](system/specs/Store.antt), which says for the store what the model says for processes in general.

By `does_the_model` in [`Turns.antt`](system/lemmas/Turns.antt), the store does what the model does: whichever processes have turns, and in whatever order, there is a run of the model that ends in the same state. So every theorem above that is about all runs holds of the store too. A turn is `turned` in [`Turn.antt`](system/specs/Turn.antt): the kernel first closes the ends that the process gave up, and only then lets it compute on its own pages, or carries out the system call that it asks for. By `always_has_room` in `Turns.antt`, no count ever gets too large on the way, which is what the store's functions ask of whoever calls them.

By `shares_no_page`, also there, no two processes ever have the same page of the machine's memory. The model has no such theorem, as its processes simply have pages of their own. The store has to choose a free one for each page that a process asks for. It always finds one if the process may still have more, since the budgets never add up to more than there are. A process that ends gives all its pages back.

[`kernel.rt`](system/src/kernel.rt) is the loop around the store. `turn` lets a process run until it asks for something, carries that out and gives it the answer, and is proved to be a `turned`. `round` gives every process one turn. By `IsReached`, whatever the kernel does after `start` is one of the runs that the theorems are about. What runs the processes is a trait, `Machine`, whose contract says what the hardware has to do: run a process on its own registers and pages, set its registers, and blank a page. It only has to do so for page frames that exist and that no two of a process's pages share, which the kernel's own proof provides.

What is missing from that is such a machine: page tables, so that a process really reaches no pages but its own, and entering and leaving ring 3. The hello kernel doesn't use any of this yet. A call only needs its own process and one channel or one child, so the kernel can let the others go on meanwhile, once each has its own lock.
