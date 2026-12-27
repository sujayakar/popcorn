# popcorn-user

This compiles Rattle programs to run in ring 3 on popcorn. The aim is that what Rattle proves of a program's source is also proved of the process, next to any others, down to the boot image.

The linker of such programs, `ulink`, is proved: a process that runs what it writes makes only the calls that the program's contract allows. A compiled worker runs in QEMU, in place of the kernel's built-in one, and does the same as that. Its source is proved to keep to a small protocol: each number that it sends is twice the last one that it received. That isn't joined to the linker's theorem yet, so nothing is proved of an image with it.

```sh
user/prototype/run.sh     # boot the kernel with the compiled worker
bazel build //user/...    # check the proofs, and build the rest
```

| | |
|---|---|
| `os/` | the system calls, as a program sees them |
| `worker/` | a program: it doubles each number that it receives, and sends that on. `worker/claim` has its protocol |
| `theory/` | proofs in the model about a program by itself |
| `calls/` | the calls' contracts, and `IsRight`, the linker's theorem |
| `host/` | the kernel as Rattle's check of a whole program sees it |
| `turns/` | the proof that a process, turn by turn, does what Rattle's theorem says of a compiled program |
| `stubs/` | the start code, the code of each call, and the routines that copy, fill and compare bytes |
| `linked/` | the proof that a linked program with those stubs is one that `turns/` is about |
| `image/` | the step from the executable that the compiler's linker makes to a process's first 128 KiB |
| `building/` | all of that together, from verified code to those bytes. Its contract is `IsRight` |
| `link/` | `ulink`: `building/` as a program that reads a file and writes one, with a proof of that too |
| `quick/` | the same linker without a proof, for programs that aren't verified |
| `prototype/` | today's kernel with the compiled worker in it |

## What a program is

**Source.** A crate with a `main`, which may use `os`. No other crate of ours may declare system calls.

**System calls.** The compiler only has the signatures of Linux's calls, so ours borrow the names of three that fit: `timerfd_gettime` receives, `fallocate` sends, and `close` closes a handle. What `send` sends goes in registers, so its words are arguments. What `receive` gets is a letter of four words in memory: two of the message's, then 0, or 1 and the handle that came with it. A call answers 0, -1 if it was refused, or -2 if the channel's other end is gone. `calls/src/Rows.antt` says what a program may ask and what may come back. Connect, spawn, wait, allocate and free are still to come.

The kernel's messages have four words, and no signature for sending has room for that many. So a program in Rattle sends two and zeros for the rest, and doesn't see the last two of what others send.

**Code.** `ulink` makes one piece of code that works at any address and starts at its first byte. Each program has 128 KiB of its own, and whoever spawns it gives its number. The prototype puts the piece in place of the built-in worker.

Most of the library's constants are tables that a program never reads. `ulink` puts those first and leaves them out. That it leaves out only such constants isn't proved. If a program did read one, the kernel would end it there. So the theorem still holds, as that is only about what a process does.

**Memory.** A program starts with no pages. Its start code allocates the first 8 of its 16, calls `main`, and exits once that returns. If it doesn't get them, it exits at once. So its maker has to give it a budget. These 32 KiB hold its variables, and above them its stack. `ulink` refuses a program whose variables leave no room for that.

## The theorem

There are three steps:

1. **The contract.** Rattle checks what `main` does with its calls, as it does for the kernel.
2. **The linker.** `IsRight` in `calls/src/Goal.antt` says that the machine code only does what that contract allows. For any verified program that is proved never to panic, and any processor that the kernel supports:

   > Take a process that starts at the linked piece, has no memory yet, and gets any answers that the kernel may give. At every moment, the calls that have been answered are ones that the contract's `always` allows.

3. **The others.** `keeps_to` in `theory/src/Keeping.antt` says that a program whose own calls are always as promised keeps its promises next to any other processes. `promises_hold` and `beside_any_code` in the model take it from there, and the kernel's theorem goes on to the boot image.

`Lives` in `theory/src/Lives.antt` is what joins these. It is the life of one process by itself: its own steps, its calls, and any answer that they may get. It doesn't mention the kernel or other processes.

The linker's theorem rests on Rattle's own about compiled programs, `follows_once_prepared`, which is about any processor and any table of calls. That is about a process whose memory is all there from the start and which nothing interrupts. `turns/` and `linked/` close the gap: ours asks for its memory page by page, its calls are traps, and the timer may stop it at any instruction and go on later on another core.

### What is proved

- `IsRight`, as the contract of `building::build`. So nothing that the compiler or the linker does with the program has to be trusted.
- `Exits` in `link/specs/Linking.antt`, as the contract of `ulink`'s `main`: if it exits with 0, it has read all of its input, no call failed, and what it wrote is right in that sense for the code that it read.
- `keeps_to`, for any program and any promises.
- `keeps_beside_any_code` in `theory/src/Worker.antt`: if the worker's calls follow its protocol, then all that it sends is even, next to processes that run any code.

### What isn't, the hardest first

1. That the boot image has the compiled code in it, and the theorem about its output for that image. The present one is about the two built-in programs.
2. That the first process, which spawns the worker, gives it the handles and the budget that it needs.
3. A contract for the worker's source, that it never panics, and that this implies `Follows` in `theory/src/Worker.antt`. `../verdict` also has to learn to check a program against these calls.

If a program is stuck or starved, that is no breach of any of this. It says what a program may do, and not that it gets anything done.

## What a program may need

| | The kernel has | A compiled program needs |
|---|---|---|
| Memory | 16 pages of 4 KiB for each process | 4112 bytes of stack beyond what its own frames take, for the compiler's theorem to say anything |
| Code and constants | 128 KiB for each program, of which the last 4 KiB are always filler | 48 KiB for the worker, filler included |
| Variables | pages that start as zeros | any that the program has |

- **Code.** The worker that is written in machine code has 72 bytes. The compiled one is so much larger because it brings all of the runtime for generic code, about 27 KiB, which the compiler's theorem asks for whether a program needs it or not. It is also compiled without optimizing.
- **Variables.** Each has to start as zeros, and no constant may hold a pointer, as a table of strings does. `ulink` refuses programs with others.
- **AVX.** It is off in ring 3, and the compiler's routines to copy and fill memory use it. `ulink` has slower ones without.
