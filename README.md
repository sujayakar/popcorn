# Popcorn

A microkernel in [Rattle](https://github.com/sujayakar/rattle), proved correct down to the bytes of its boot image. It asks you for the code of a process, runs that next to two processes that are proved, and shows that you couldn't harm them.

```
Two proved processes are ready. Type the code of a third, in hex:
01100000 01500001 02445000 10000000 05000030
The first process wrote:
2 4 6 8 10 12 14 16 18 20 22 24 26 28 30 32 34 36 38 40 42 44 46 48 50 52 54 56 58 60 62 64
```

It isn't a whole microkernel yet. There is no ring 3, so processes run on a tiny machine that the kernel plays in software, with its own instructions. There is one core, the programs are built into the kernel, and nothing is proved about whether it ever finishes.

## Running it

This needs x86-64 Linux with AVX2, 16 GiB of memory, gcc, QEMU, and [Bazelisk](https://bazel.build/install/bazelisk) installed as `bazel`.

```sh
./setup.sh         # get Rattle and its prebuilt compiler
./run.sh           # verify the kernel, build its image, and boot that in QEMU
./run.sh --unverified  # the same without the wait for the proofs
./run.sh --ring3     # the kernel with x86 processes in ring 3, which isn't proved yet
bazel build //...  # check our proofs
bazel test //...   # check that they are about the boot stub that is built
bazel test //klink/image:linker_proofs  # check the proofs of the compiler's linker
```

The first build also builds Rattle's proof checker and linker, and checks the logic that the proofs are in. That takes far longer than any later build. If it runs out of memory, add `--jobs=2` to `bazel`.

## Breaking it

Your process is the attacker. The first process starts it, and a worker. Whatever number you send, the worker doubles and sends on to the first process, which writes it to its page. When all have had 1000 turns, the kernel prints that page. You win if there is an odd number in it. It is proved that there never is.

Type up to 18 instructions of 8 hex digits each, and then Enter. What isn't a digit shows as a space and is left out. `r`, `s` and `t` stand for registers, of which there are 16, each with 64 bits.

| | | | |
|---|---|---|---|
| `01rvvvvv` | r = v | `10000000` | send on the channel with handle r1 |
| `02rst000` | r = s + t | `11000000` | receive |
| `03rst000` | r = s - t | `12000000` | close |
| `04rs0000` | r = s | `13000000` | make a channel |
| `05vvvvvv` | go to v | `14000000` | start a process |
| `06rvvvvv` | go to v unless r = 0 | `15000000` | wait for a child to end, and take back what it had |
| `07rst000` | r = word t of page s | `16000000` | get a page |
| `08rst000` | word t of page s = r | `17000000` | give a page back |

Any other code ends the process, and so does reading or writing a page that it doesn't have. A call says in r0 if it worked, which is 0. Your code starts at 46, after that of the other two, with 0 in all registers. The handle of your channel to the worker is 0, and a number to send goes in r4. So the code above counts up in r4: set r1 to 0 and r5 to 1, add r5 to r4, send, and go to 48. [`Tiny.antt`](model/src/Tiny.antt) says what each call takes from the registers and what it leaves there.

## Parts

| | |
|---|---|
| `boot/` | The boot stub: from a Multiboot loader's 32-bit entry to 64-bit code |
| `kernel/` | The kernel, as a Rattle library. Building it proves that it has no undefined behavior, never panics, and uses the machine's ports only to do what [`Session.antt`](spec/src/Session.antt) asks |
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
| `model/` | The microkernel as its processes see it, what it keeps apart, and proofs of programs |
| `system/` | The microkernel's own code: its processes, channels and pages, all system calls, and the loop around them |
| `tiny/` | The tiny machine, which runs the processes, and the programs that are proved |
| `ring3/` | A proof of what x86 code in ring 3 can do to the machine, which the kernel doesn't use yet |
| `native/`, `boot/ring3.S` | The kernel with ring 3. It takes x86 code in hex, such as `ebfe`, and isn't proved yet |
| `third_party/rattle` | The toolchain, and its model of x86 |

## What is proved

[`Boots.antt`](spec/src/Boots.antt) states the goal, `Boots image`: from the loader's handoff on, a machine with the image never traps, never leaves what the model describes, and uses its ports only as a specification allows. If its devices answer, it does all of what the specification asks for.

- **Proved: the boot stub.** By `linked_boots` in [`Theorem.antt`](spec/src/Stub/Theorem.antt), the image boots if its kernel is correct from the state in which the stub leaves the machine. That is for every order in which the processor may run ahead, cache translations or evict them.
- **Proved: the linking.** If `boot_image::link` returns an image, then by `image_boots` in [`Boots.antt`](klink/image/lemmas/Boots.antt) that image boots, if the program is correct from the state where every item of its objects is in memory at its address, with its code relocated, and the processor is at its first instruction.
- **Proved: the kernel's source.** `bazel build //verdict` checks all the code that `main` reaches as one program, on a machine whose only system calls are the ports: it is safe, never panics, and does to its ports only what `Session.antt` allows. That doesn't say that it finishes, which Rattle's contracts can't express here.
- **Proved: from the source to the ports.** By `is_correct` in [`Correct.antt`](klink/running/lemmas/Correct.antt), a machine that runs a compiled kernel does to its ports what the source does. [`Claimed.antt`](klink/running/lemmas/Claimed.antt) gets what that needs of the source from the check above. It assumes that the code is a correct compilation in place.
- **Proved: all of it put together.** By `kernel_boots` in [`Kernel.antt`](klink/linked/lemmas/Kernel.antt), the image that `boot_image::link` returns has `NeverStrays image`: from the loader's handoff on, the machine uses its ports only as `Session.antt` allows. That is `Boots` without the part about finishing. The proof covers our start code, our other stubs, and how the compiled code uses them, on a machine without Linux.
- **Proved: from the verified code to the image.** The contract of `building::build` in [`klink/building`](klink/building/src/lib.rt) is that the image it returns `Boots` the kernel, as [`Building.antt`](klink/building/specs/Building.antt) has it: if the boot stub is ours, and the code it was given is verified as `bazel build //verdict` does, then `NeverStrays image`. So nothing that the compiler or the linker does on the way has to be trusted.
- **Not proved:** the few lines of klink's `main` that read the two files and write what `build` returns. Bazel gives it the file that `//verdict` writes, and a test compares the boot stub's bytes with the proved ones.
- **Not proved:** that the kernel ever finishes, which is the rest of `Boots`.

The kernel's ports are system calls to Rattle. The prebuilt compiler knows only Linux's, so writing a port goes by the name `fchmod` and reading one by `dup`.

`verdict/` checks the program with a copy of Rattle's own prover. The original can only check a program for Linux, so the copy has the names of Linux's calls and loader replaced by those in `calls/`. It takes about 6 minutes and 9 GB of memory, since AnTT has to check the logic and the crates again with this executable.

The linker's part rests on two promises that [our fork of Rattle](third_party/rattle) adds to the contract of the compiler's linker: that the program is in place wherever a loader puts the file, and what the file's headers are. Neither changes the linker's code, so the prebuilt compiler still works with it.

[`Handoff.antt`](spec/src/Handoff.antt) and `IsHost` in `Boots.antt` say what is assumed of the loader and the processor.

## The microkernel

[`System.antt`](model/src/System.antt) is a model of the system calls: processes with their own pages, which make other processes and channels as they run, and pass messages to each other. A message can carry the right to send on another channel. The right to receive can't be sent, only given to a new process, so there is always a process that can receive what is on its way. The kernel does what the model says, and programs are proved against the model.

These theorems, in [`Theorems.antt`](model/src/Theorems.antt), are proved of the model, for every program and every order in which several cores may run them:

- **`cut_off`**: if no channel leads from some processes to the others, then those inside go through the same states whether the others run or not, and whatever the others hold. So the others can't harm them, and they can't find out anything about the others.
- **`as_if_alone`**: a new process that got no channel from its maker, with all that comes of it, does what it would do if it were the only process there is.
- **`never_runs_out`**: the kernel needs no more memory than it had at the start, whatever processes and channels come and go. The first process is given all pages and slots there are. All pages in use never come to more than that, and nor do all processes and channels.
- **`nothing_is_lost`**: whatever the processes do and however they end, once the first process has taken back all its children, it has every page again that there was at the start. Once it holds no channel either, it has every slot.
- **`ends_are_once`**: an end of a channel is never copied and never lost. It is always in exactly one place: some process has it, or it is on its way in a message, or it is closed.
- **`can_be_forgotten`**: once a process has ended and its maker has taken back what it had, it never does anything again. So the kernel can use its slot for another.
- **`promises_hold`**: programs that are each proved on their own add up. One says what may be sent on each channel and proves of each program that it only sends that, supposing that it only receives that. Then it is so of the whole system, always.
- **`beside_any_code`**: that still holds next to programs that nothing is known about, as long as they never get an end of a channel about which something was promised.

[`Programs.antt`](model/src/Programs.antt) uses the last one for programs of a [tiny machine](model/src/Tiny.antt), which has 16 registers and 17 instructions. The first program starts an attacker and a worker. The worker doubles whatever the attacker sends it, and sends that on to the first program, which writes it down. Each process runs its own copy of the code. By `only_even`, there are never any but even numbers in the first program's pages, whatever code the attacker runs. The two proofs have a line for each instruction, and nothing is known about the attacker but that it is a list of instructions.

That carries through to the image. [`Session.antt`](spec/src/Session.antt) says that what the kernel prints is what the model has in the first program's page, for the code that was typed and for some order in which the processes had turns. The kernel may choose the order. So by `all_are_even`, also there, the numbers are even, whatever was typed.

By `never_shows_odd` in [`Screen.antt`](spec/src/Screen.antt), an image that `NeverStrays` has this property: once the machine has written to its exit port, all that it has shown is the greeting, the digits and spaces of what was typed, and then nothing but 32 even numbers. If the first process had ended, it would show a line that says so in place of the numbers.

`cut_off` and `as_if_alone` say nothing about time, so a program may still learn something from how long it waits.

[`system/`](system/src/lib.rt) has the first code of the microkernel: a store of 64 processes, 64 channels and 256 pages, in fixed memory, and all of the system calls. Each call is verified against its specification in [`Store.antt`](system/specs/Store.antt), which says for the store what the model says for processes in general.

By `does_the_model` in [`Turns.antt`](system/lemmas/Turns.antt), the store does what the model does: whichever processes have turns, and in whatever order, there is a run of the model that ends in the same state. So every theorem above that is about all runs holds of the store too. A turn is `turned` in [`Turn.antt`](system/specs/Turn.antt): the kernel first closes the ends that the process gave up, and only then lets it compute on its own pages, or carries out the system call that it asks for. By `always_has_room` in `Turns.antt`, no count ever gets too large on the way, which is what the store's functions ask of whoever calls them.

By `shares_no_page`, also there, no two processes ever have the same page of the machine's memory. The model has no such theorem, as its processes simply have pages of their own. The store has to choose a free one for each page that a process asks for. It always finds one if the process may still have more, since the budgets never add up to more than there are. A process that ends gives all its pages back.

[`kernel.rt`](system/src/kernel.rt) is the loop around the store. `turn` lets a process run until it asks for something, carries that out and gives it the answer, and is proved to be a `turned`. `round` gives every process one turn. By `IsReached`, whatever the kernel does after `start` is one of the runs that the theorems are about. What runs the processes is a trait, `Machine`, whose contract says what the hardware has to do: run a process on its own registers and pages, set its registers, and blank a page. It only has to do so for page frames that exist and that no two of a process's pages share, which the kernel's own proof provides.

[`tiny/`](tiny/src/lib.rt) is such a machine in software. It runs the tiny machine's instructions as [`Tiny.antt`](model/src/Tiny.antt) says, one per turn. `outcome` starts the kernel on it with the two programs and the attacker's code, and its contract says that the result is what the model gets.

A machine in hardware is still missing: page tables, so that a process really reaches no pages but its own, and entering and leaving ring 3. That is what it takes to run real x86 code as the attacker.

[`ring3/`](ring3/src/Together.antt) has the proof that this will rest on, for the x86 model with its store buffers, cached translations and speculation. By `run_together`, while programs run in ring 3 on all processors of a machine, no byte of the kernel's memory changes, whatever the bytes of the programs are and in whatever order things happen. By `leave_together`, when one of them takes an exception or an interrupt, the kernel begins with its memory and its registers as it left them. A program writes only to its own pages. The page tables change only where the processor marks an entry as accessed or dirty.

That needs page tables that are set up well. [`Tables.antt`](ring3/src/Tables.antt) says what the kernel has to see to: a page that isn't the program's belongs to the kernel alone, or is below a table that is read-only as a whole. It isn't enough for only the last entry to be read-only, as the processor may mark such an entry dirty, and then it is a shadow stack, which `call` writes to. [`Space.antt`](ring3/src/Space.antt) has tables for one program that do, with any pages for it at any addresses under one table, and with the kernel's memory in them for the kernel. [`Layout.antt`](ring3/src/Layout.antt) puts such programs together on a machine. What else is open:

- It covers every instruction of the x86 model. The kernel has to set the processor up for that, and [`Stays.antt`](ring3/src/Stays.antt) lists what it asks for. `Settings` has what is switched off, such as x87, SSE and AVX, which the kernel doesn't save, and `syscall`. `Boards` has the descriptor tables: no gate lets a program in, there is none for debug exceptions, and there is no map of ports. So a program calls the kernel with an instruction that faults.
- Of what the processor notes when a program faults, the kernel can't rely on `CR2`, `DR6`, `DR7.GD` and `DEBUGCTL` being as it left them.
- Where the model says that it doesn't cover some behaviour, it is stuck, and the theorems say nothing about what comes next.
- It ends where the kernel takes over. Delivering the exception, and the kernel's own code after that, aren't covered.
- It says nothing about what a program can read.
- Devices write only to pages that are theirs, which has to be assumed of them.

A system call only needs its own process and one channel or one child, so on several cores the kernel can let the others go on meanwhile, once each has its own lock.
