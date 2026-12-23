# Popcorn

A microkernel in [Rattle](https://github.com/sujayakar/rattle), proved correct down to the bytes of its boot image. It asks you for x86 machine code, runs that in ring 3 next to two processes that are proved, and shows that you couldn't harm them.

```
Two proved processes are ready. Type the machine code of a third, in hex:
bf00000000 ffc3 4989da ba00000000 b810000000 0f0b ebe8
The first process wrote:
2 4 6 8 10 12 14 16 18 20 22 24 26 28 30 32 34 36 38 40 42 44 46 48 50 52 54 56 58 60 62 64
```

It does that on two cores at once, each with a kernel of its own. So you can attack from one while the other has work to do.

It isn't a whole microkernel yet. Programs are built into the kernel or typed, and processes on different cores can't talk to each other. All three processes are x86 machine code and run the same way.

## Running it

This needs x86-64 Linux with AVX2, 16 GiB of memory, gcc, QEMU 9 or later, and [Bazelisk](https://bazel.build/install/bazelisk) installed as `bazel`.

```sh
./setup.sh         # get our fork of Rattle and the prebuilt compiler that builds it
./run.sh           # verify the kernel, build its image, and boot that in QEMU
./run.sh --unverified  # the same without the wait for the proofs
./run.sh --both    # the same, and wait until you connect to the second core's terminal, too
bazel build //...  # check our proofs
bazel test //...   # check that they are about the boot stub that is built
bazel test //klink/image:linker_proofs  # check the proofs of the compiler's linker
```

The first build also builds the fork's own compiler, proof checker and linker, and checks the logic that the proofs are in. That takes far longer than any later build. If it runs out of memory, add `--jobs=2` to `bazel`.

## Breaking it

Your process is the attacker. The first process starts it, and a worker. Whatever number you send, the worker doubles and sends on to the first process, which writes it to its page. When all have had 300 turns, the kernel prints that page. You win if there is an odd number in it, or if you get the kernel to do anything but print it. It is proved that you can't.

Type up to 256 bytes of 64-bit machine code in hex, and then Enter. What isn't a hex digit shows as a space and is left out. Your code starts at `0x8000000`, with `rsp` at `0x8002000` and 0 in the other registers. The page with number n is at `0x8001000 + 256 * n`, for n below 16. You have none at first, so what you write there is lost until you ask for one. That goes for the stack too, which is page 15. A timer interrupts you, so `ebfe` hangs nothing.

`ud2` calls the kernel, with the call's number in `rax`:

| `rax` | | |
|---|---|---|
| `0x10` | send | on the channel with handle `rdi`, the words in `rcx`, `r8`, `r9` and `r10`. If `rdx` isn't 0, the handle `rsi` goes with them |
| `0x11` | receive | on the handle `rdi` |
| `0x12` | close | the handle `rdi` |
| `0x13` | connect | makes a channel |
| `0x14` | spawn | a process that starts at `rdi`, with the pages and handles whose bits are set in `rsi` and `rdx`, and a budget of `rcx` pages and `r8` slots |
| `0x15` | wait | for the child `rdi` to end, and take back what it had |
| `0x16` | allocate | a page, at place `rdi` |
| `0x17` | free | the page at place `rdi` |

Anything else that traps ends the process, and the kernel says where. `rax` is 0 after a call that worked. The handle of your channel to the worker is 0. So the code above counts up in `ebx`, sends that, and starts again.

With `--both`, the second core asks you for code as well, at `telnet 127.0.0.1 4555`. This tries to write where the first core's kernel is:

```
48b80000100000000000 c600cc ebfe
The first process wrote:
0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
A process in ring 3 has ended, at 000000000800000a on trap 14.
```

The first core's kernel ends the machine when it is done, so type at the second one first.

## Parts

| | |
|---|---|
| `boot/` | The boot stub: from a Multiboot loader's 32-bit entry to 64-bit code. It also has the gates: into ring 3 and back, and to the memory that the kernel shares with ring 3 |
| `kernel/` | The kernel, as a Rattle library. Building it proves that it has no undefined behavior, never panics, and uses the machine's ports only to do what [`Session.antt`](session/src/Session.antt) asks |
| `os/` | The ports and the gates, which take the place of system calls |
| `calls/` | What the ports and the gates do, as Rattle's logic describes system calls |
| `verdict/` | A check of the whole program: the kernel with every Rattle function it reaches, down to the ports |
| `klink/` | The linker, in Rattle: from the verified code of the kernel to its boot image |
| `klink/building/` | All that klink does between reading and writing files: it compiles the kernel, adds what that calls, and links. Its contract is the theorem about the image |
| `klink/running/` | A proof that the kernel's code, once started, runs on the bare machine as its source says |
| `klink/linked/` | A proof that the objects make the kernel boot, once they are linked: its start code, stubs and compiled code |
| `klink/stubs/` | The start code and the other machine code that a kernel needs, proved to be the instructions that `running/` and `linked/` are about |
| `klink/image/` | The part of the linker that makes the image of them and the boot stub, with its proof |
| `klink/joining/` | The part that builds both kernels and makes one image of them. Its contract is the theorem about the whole machine |
| `session/` | What a kernel does at its ports |
| `spec/` | What it means for the image of one kernel to be correct on one processor, and the proofs, in AnTT |
| `second/` | How the second core's kernel, boot stub, linker and proofs come from the first one's |
| `cores/` | What it means for an image to be correct on a machine with several processors, and the proof that it is if the image of each kernel is |
| `model/` | The microkernel as its processes see it, what it keeps apart, and proofs of programs |
| `system/` | The microkernel's own code: its processes, channels and pages, all system calls, and the loop around them |
| `ring3/` | A proof of what x86 code in ring 3 can do to the machine |
| `third_party/rattle` | The toolchain, and its model of x86 |

## What is proved

For the machine as a whole, [`Claims.antt`](cores/src/Claims.antt) has the goal, and the section on [several cores](#several-cores) explains it. That comes from a theorem about each kernel on a processor of its own, which is what this section is about.

[`Boots.antt`](spec/src/Boots.antt) states the goal, `Boots image`: from the loader's handoff on, the kernel never traps, only processes in ring 3 do, the machine never leaves what the model describes, and uses its ports only as a specification allows. If its devices answer, it also gets to the end of what the specification asks for.

- **Proved: the boot stub.** By `linked_boots` in [`Arrived.antt`](spec/src/Stub/Arrived.antt), the image boots if its kernel is correct from the state in which the stub leaves the machine. That is for every order in which the processor may run ahead, cache translations or evict them.
- **Proved: ring 3 and back.** [`Laps.antt`](spec/src/Stub/Laps.antt) follows the machine from where the kernel enters ring 3. Whatever code is there, and whenever the timer interrupts it, the machine uses no port, and the only way out is back to where the kernel called, with the kernel's memory and registers as they were. That rests on [`ring3/`](ring3/src/Together.antt), which goes through every instruction of the x86 model.
- **Proved: what a process does there is what it does by itself.** [`Alone.antt`](spec/src/Alone.antt) says what x86 code makes of its registers and its two pages, with nothing about the kernel or any other process in it. By `HasBeenHonest` in [`Windows.antt`](klink/running/lemmas/Windows.antt), every turn in ring 3 is one of those. So the bytes that were typed are what runs, and nothing of the kernel or of another process can show in what they do.
- **Proved: the linking.** If `boot_image::link` returns an image, then by `image_boots` in [`Boots.antt`](klink/image/lemmas/Boots.antt) that image boots, if the program is correct from the state where every item of its objects is in memory at its address, with its code relocated, and the processor is at its first instruction.
- **Proved: the kernel's source.** `bazel build //verdict` checks all the code that `main` reaches as one program, on a machine whose only system calls are the ports and the gates: it is safe, never panics, and does to its ports only what `Session.antt` allows. It also ends, if it reads its ports only so many times and every call returns. `#![total]` in [`main.rt`](kernel/src/main.rt) asks for that.
- **Proved: from the source to the ports.** By `is_correct_there` in [`Whole.antt`](klink/running/lemmas/Whole.antt), a machine that runs a compiled kernel does to its ports what the source does. [`Claimed.antt`](klink/running/lemmas/Claimed.antt) gets what that needs of the source from the check above. It assumes that the code is a correct compilation in place.
- **Proved: all of it put together.** By `kernel_boots` in [`Kernel.antt`](klink/linked/lemmas/Kernel.antt), the image that `boot_image::link` returns has `IsCorrect image`, which is `Boots` with what `Session.antt` allows. The proof covers our start code, our other stubs, and how the compiled code uses them, on a machine without Linux.
- **Proved: from the verified code to the image.** The contract of `building::build` in [`klink/building`](klink/building/src/lib.rt) is that the image it returns `Boots` the kernel, as [`Building.antt`](klink/building/specs/Building.antt) has it: if the boot stub is ours, and the code it was given is verified as `bazel build //verdict` does, then `IsCorrect image`. So nothing that the compiler or the linker does on the way has to be trusted.
- **Proved: every turn of a process ends.** The boot stub starts the timer that the processor has of its own, and nothing ever stops it. By `turns_end` in [`Boots.antt`](spec/src/Boots.antt), an exception or an interrupt takes the processor from a process, whatever its code does, unless it first tries something that the x86 model leaves out. [`Ticking.antt`](spec/src/Stub/Ticking.antt) has the proof: the timer comes ever closer to its interrupt, which is then sent, requested, and taken. It assumes of the hardware what `IsFair` lists: time passes, the processor and its devices go on, and a processor that could take the timer's interrupt from some time on does take it. That last one is stronger than what the x86 model promises. A process that loads `ss` again and again delays interrupts by an instruction each time, and the model lets that go on for ever. By `comes_home` in [`Trips.antt`](spec/src/Stub/Trips.antt), the handler then gets back to the kernel.
- **Proved: the stub gets through.** By `gets_to_kernel` in [`Arrived.antt`](spec/src/Stub/Arrived.antt), a fair processor that the loader starts gets to the kernel's first instruction. By `comes_home`, every call of a gate gets back to the kernel too. Both also allow for a step beyond the model. [`Ending.antt`](spec/src/Stub/Ending.antt) has what they share: each step of the way leaves it no longer, and each instruction shorter.
- **Proved: the kernel gets to its end.** By `finishes` in [`Boots.antt`](spec/src/Boots.antt), the machine can't run for ever without having printed all that `Session.antt` asks for and ended itself. That assumes `IsFair`, and `Answers`: the serial port never lets the kernel ask more than so many times in a row whether it can send or has a key. It allows for two other ends: a process may try an instruction that the x86 model leaves out, and the kernel may report that it is out of stack. The proof is by contradiction, so it doesn't say after how many steps. A run without an end would be one of the kernel's source too, by `it_ends` in [`Epochs.antt`](klink/running/lemmas/Epochs.antt). That source would have to read its ports for ever, and by `session_reads` in [`Reads.antt`](spec/src/Reads.antt) a session reads them only so often.
- **Proved: from two kernels to one image.** The contract of `joining::build` in [`klink/joining`](klink/joining/src/lib.rt) is that the file it returns is right for a machine with several processors, as [`Joining.antt`](klink/joining/specs/Joining.antt) has it: if both boot stubs are ours, and the code of both kernels is verified, then `IsCorrect file`.
- **Not proved:** the few lines of klink's `main` that read the files and write what `build` returns. Bazel gives it the files that `//verdict` writes, and a test compares the bytes of each boot stub with the proved ones.

The kernel's ports and gates are system calls to Rattle. The prebuilt compiler knows only Linux's, so they go by those names: writing a port is `fchmod`, reading one `getsid`, writing shared memory `ftruncate`, reading it `dup2`, and entering ring 3 `sync`. [Our fork of Rattle](third_party/rattle) changes one thing in its logic: total code may make these five calls. Its claims that a program ends then assume that each of them returns, and that `getsid` is called only finitely often. That goes for programs for Linux too.

`verdict/` checks the program with a copy of Rattle's own prover. The original can only check a program for Linux, so the copy has the names of Linux's calls and loader replaced by those in `calls/`. It takes about 6 minutes and 9 GB of memory, since AnTT has to check the logic and the crates again with this executable.

The linker's part rests on two promises that the fork adds to the contract of the compiler's linker: that the program is in place wherever a loader puts the file, and what the file's headers are. The prebuilt compiler accepts only the logic that it was built with. So here it builds nothing but the fork's compiler, and that one checks and compiles all the rest.

[`Handoff.antt`](spec/src/Handoff.antt) says what is assumed of the loader, and `IsHost` and `quiet` in `Boots.antt` what is assumed of the processor, its memory and its devices. In the end it all rests on the x86 model, on AnTT, and on the machine doing what the model says.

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

[`Programs.antt`](model/src/Programs.antt) uses the last one for the two programs that are built in, whose machine code is in [`Facts.antt`](model/src/Facts.antt). The first program starts your code and a worker. The worker doubles whatever your code sends it, and sends that on to the first program, which writes it down. The two proofs have a line for each instruction, whose meaning [`Code.antt`](model/src/Code.antt) gives in a few lines. Nothing is supposed of your code: on each of its turns it may write anything to its own pages, or make any call. By `only_even`, there are never any but even numbers in the first program's pages all the same.

That those few lines are what a processor does with these bytes is proved too, by `code_obeys` in [`Theorem.antt`](spec/src/Stub/Theorem.antt), from the x86 model's own instructions. [`Walked.antt`](spec/src/Stub/Walked.antt) runs each instruction of the two programs on every choice that the model leaves open, and [`Obeys.antt`](spec/src/Stub/Obeys.antt) puts these together to all that a process does in a turn, wherever the timer stops it.

That carries through to the image. [`Session.antt`](session/src/Session.antt) says that what the kernel prints is what the model has in the first program's page, for some order in which the processes had turns, each of which did what its own bytes do on the machine.

By `never_shows_odd` in [`Screen.antt`](spec/src/Screen.antt), an image that is correct by `IsCorrect` has this property, and by the one in [`cores/`](cores/src/Screen.antt) so has each kernel of an image with two: once the machine has written to its exit port, all that it has shown is the greeting, the digits and spaces of what was typed, then nothing but 32 even numbers, and a line about the last process in ring 3 that ended, if any did. If the first process had ended, it would show a line that says so in place of the numbers.

`cut_off` and `as_if_alone` say nothing about time, so a program may still learn something from how long it waits. The same goes for `Alone.antt`, which leaves some more open:

- when the timer stops a process, and what a clock, a random number generator or a question about the processor itself answers;
- the selectors in `ds`, `es`, `fs` and `gs`, which the gate does reset, but the theorem doesn't say so;
- registers that only AVX-512, AMX and APX have, which the kernel never turns on, and what `monitor` and `xrstor` note;
- of what a process leaves behind, the address where it stopped if that was a double fault, and the upper halves of its registers if it wasn't in 64-bit mode.

[`system/`](system/src/lib.rt) has the microkernel's data: a store of 64 processes, 64 channels and 256 pages, in fixed memory, and all of the system calls. Each call is verified against its specification in [`Store.antt`](system/specs/Store.antt), which says for the store what the model says for processes in general.

By `does_the_model` in [`Turns.antt`](system/lemmas/Turns.antt), the store does what the model does: whichever processes have turns, and in whatever order, there is a run of the model that ends in the same state. So every theorem above that is about all runs holds of the store too. A turn is `turned` in [`Turn.antt`](system/specs/Turn.antt): the kernel first closes the ends that the process gave up, and only then lets it compute on its own pages, or carries out the system call that it asks for. By `always_has_room` in `Turns.antt`, no count ever gets too large on the way, which is what the store's functions ask of whoever calls them.

By `shares_no_page`, also there, no two processes ever have the same page of the machine's memory. The model has no such theorem, as its processes simply have pages of their own. The store has to choose a free one for each page that a process asks for. It always finds one if the process may still have more, since the budgets never add up to more than there are. A process that ends gives all its pages back.

[`kernel.rt`](system/src/kernel.rt) puts the store together with what runs the processes, which is a trait, `Machine`. `carry_out` does what a process has asked for and gives it the answer. [`turns.rt`](kernel/src/turns.rt) is the loop around that. A turn lets a process run until it asks for something or its time is up, and is proved to be a `turned`. By `IsReached`, whatever the kernel does after `start` is one of the runs that the theorems are about.

The kernel's `Machine` is in [`machine.rt`](kernel/src/machine.rt). All pages are in the kernel's own memory. For a turn, the kernel copies the process's code, pages and registers into a window, which ring 3 sees as two pages of 4 KiB, enters ring 3, and copies them back once that traps. Before that it clears what registers of its own a process could read. The contract of `run` says that a process changes only its own pages and its own registers, and that the change is one that `Alone.antt` allows. That holds because the rest is Rattle values that never leave the kernel's memory, which the gate into ring 3 is proved to leave alone.

### What ring 3 can do

[`ring3/`](ring3/src/Together.antt) is about the x86 model with its store buffers, cached translations and speculation. By `run_together`, while programs run in ring 3 on all processors of a machine, no byte of the kernel's memory changes, whatever the bytes of the programs are and in whatever order things happen. By `leave_together`, when one of them takes an exception or an interrupt, the kernel begins with its memory and its registers as it left them. The page tables change only where the processor marks an entry as accessed or dirty.

That needs page tables that are set up well. [`Tables.antt`](ring3/src/Tables.antt) says what the kernel has to see to: a page that isn't the program's belongs to the kernel alone, or is below a table that is read-only as a whole. It isn't enough for only the last entry to be read-only, as the processor may mark such an entry dirty, and then it is a shadow stack, which `call` writes to. The boot stub has one set of tables, in which only the window is ring 3's. What else to know:

- It covers every instruction of the x86 model, with the processor set up as [`Stays.antt`](ring3/src/Stays.antt) asks. What the kernel doesn't save is switched off in ring 3, such as x87, SSE and AVX, and so is `syscall`. A program calls the kernel with `ud2`, which always traps.
- Of what the processor notes when a program faults, the kernel can't rely on `CR2`, `DR6`, `DR7.GD` and `DEBUGCTL` being as it left them, and doesn't use them.
- Where the model says that it doesn't cover some behaviour, it is stuck, and the theorems say nothing about what comes next.
- [`Alone.antt`](spec/src/Alone.antt) then says what a process reads: its own two pages, the processor's tables, and nothing else.
- Devices write only to pages that are theirs and don't interrupt, which has to be assumed of them. The boot stub turns off the pins by which the PC's old interrupt controller could.

## Several cores

Each core has a kernel of its own, with its own 8 MiB of memory, its own page tables and its own serial port. The kernels share nothing, so there are no locks, and neither ever waits for the other. That is a *multikernel*, as in [Barrelfish](https://www.sigops.org/s/conferences/sosp/2009/papers/baumann-sosp09.pdf). Every core maps only its own memory, so what one does can't reach another.

The second kernel is the same source, verified a second time. All of its addresses are 8 MiB further on, and its ports are other ones. [`move.pl`](second/move.pl) changes those numbers in a copy of the kernel, the linker and the proofs when Bazel loads them, and AnTT and Rattle check the copy as they check the original. So that script isn't trusted.

The boot stub of the first kernel has code that starts the processor with APIC ID 1. It writes 32 bytes to the page at `0x8000`, where that processor wakes up in 16-bit mode, and sends it an INIT and then a start-up message. The other stub has the 32-bit code that comes next. Any other processors stay asleep.

[`Claims.antt`](cores/src/Claims.antt) says what is proved of a machine with any number of processors, from the loader's handoff on. By `both_correct` in [`Session.antt`](cores/src/Session.antt), it is so if each image is correct for one processor:

- **`is_safe`**: each of the two processors uses its ports only as its own kernel's specification allows, whatever the other does and whoever attacks from there. The others use none. Only processes trap, and nothing leaves what the model describes, but for a process that tries something the model leaves out. No processor ever writes outside its own memory, or reads memory that another writes to.
- **`turns_end`**: on whichever processor a process runs, its turn ends.
- **`first_finishes`**: the first kernel gets to its end, if its serial port answers.
- **`second_finishes`**: so does the second, once it has taken the start-up message.

The last one says "once" for a reason. The x86 model lets messages between processors overtake each other, and a processor drops a start-up message that comes before it has reset. So the model has runs in which the second processor never wakes, and no kernel could rule that out without asking again and again. All the rest holds in those runs too.

The proof is in three parts. [`Many/`](cores/src/Many.antt) takes a machine with several processors apart: if each keeps to its own memory, then what one of them does is a run of a machine with only that processor. [`Lead/`](cores/src/Lead.antt) follows the start code of both through the model, and [`Whole/`](cores/src/Whole.antt) puts these together with the theorem about each kernel.

What is assumed, beyond what one processor needs, is in [`Loaded.antt`](cores/src/Loaded.antt) and in `IsHost` and `IsFair` in `Claims.antt`: the other processors are halted with interrupts off, as after a reset. None of them remembers old code for the image's memory. There is memory at `0x8000`, and from 1 MiB to 16 MiB. The boot processor doesn't have APIC ID 1. By `meets_loaded` in [`Witness.antt`](cores/src/Tests/Witness.antt), such a machine can exist, for any number of processors.

## What is next

Channels between processes on different cores, and programs in a file system image.
