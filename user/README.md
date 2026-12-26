# popcorn-user

This compiles Rattle programs to run in ring 3 on popcorn. The aim is that what Rattle proves of a program's source is also proved of the process, next to any others, down to the boot image.

It is a prototype. A compiled worker runs in QEMU, in place of the kernel's built-in one, and does the same. The step from its source to its machine code isn't proved, and neither is a contract for its source. What is proved is how a program that was proved by itself fits in with the others.

```sh
user/prototype/run.sh     # boot the kernel with the compiled worker
bazel build //user/...    # check the proofs, and build the rest
```

| | |
|---|---|
| `os/` | the system calls, as a program sees them |
| `worker/` | the program: it doubles each number that it receives, and sends that on |
| `link/` | `ulink`, which makes the MIR of a program into code for ring 3 |
| `prototype/` | today's kernel with that code in it |
| `theory/` | proofs in the model about a program by itself |
| `calls/` | the calls' contracts, and the theorem to prove of the linker |

## What a program is

**Source.** A crate with a `main`, which may use `os`. No other crate of ours may declare system calls.

**System calls.** The compiler only has the signatures of Linux's calls, so ours borrow the names of three that fit: `read` receives, `write` sends, and `close` closes a handle. A message is a letter of six words: its four, then 0, or 1 and the handle that goes with it. A call answers 0, 1 if it was refused, or 2 if the channel's other end is gone. `calls/src/Rows.antt` says what a program may ask and what may come back. Connect, spawn, wait, allocate and free are still to come.

**Code.** `ulink` makes one piece of code that works at any address and starts at its first byte. All processes share one page of code, so the prototype puts the piece behind the built-in programs. Whoever spawns the program gives its address.

**Memory.** A program starts with no pages. Its start code allocates the last few of its 16 for a stack, calls `main`, and exits once that returns. If it doesn't get them, it exits at once. So its maker has to give it a budget. The compiled worker asks for 8 pages, which are 2 KiB.

## The theorem

There are three steps:

1. **The contract.** Rattle checks what `main` does with its calls, as it does for the kernel.
2. **The linker.** `IsRight` in `calls/src/Goal.antt` says that the machine code only does what that contract allows. For any verified program and any processor that the kernel supports:

   > Take a process that starts at the linked piece, has no memory yet, and gets any answers that the kernel may give. At every moment, the calls that have been answered are ones that the contract's `always` allows.

3. **The others.** `keeps_to` in `theory/src/Keeping.antt` says that a program whose own calls are always as promised keeps its promises next to any other processes. `promises_hold` and `beside_any_code` in the model take it from there, and the kernel's theorem goes on to the boot image.

`Lives` in `theory/src/Lives.antt` is what joins these. It is the life of one process by itself: its own steps, its calls, and any answer that they may get. It doesn't mention the kernel or other processes.

The linker's theorem can reuse most of what Rattle proves for a bare machine. `follows_once_prepared` is about any processor and any table of calls. What has to be new is the bottom, which is about ring 0 there: a processor in ring 3, whose calls are traps, and which the timer may stop at any instruction.

### What is proved

- `keeps_to`, for any program and any promises.
- `keeps_beside_any_code` in `theory/src/Worker.antt`: if the worker's calls follow its protocol, then all that it sends is even, next to processes that run any code.

### What isn't, the hardest first

1. `IsRight` for `ulink`. It is only a type so far. This needs the compiler's theorem for ring 3, and proofs for the start code, the stubs of the calls and the byte routines.
2. Larger pages in the kernel, without which `IsRight` says nothing. See below.
3. That the boot image has the compiled code in it, and the theorem about its output for that image. The present one is about the two built-in programs.
4. That the first process, which spawns the worker, gives it the handles and the budget that it needs.
5. A contract for the worker's source, and that it implies `Follows` in `theory/src/Worker.antt`.
6. That the table in `calls/` agrees with the signatures that the compiler has for these names.

If a program is stuck or starved, that is no breach of any of this. It says what a program may do, and not that it gets anything done.

## What is in the way today

| | Today | A compiled program needs |
|---|---|---|
| Memory | 16 pages of 256 bytes, so 4096 bytes | 4112 bytes of stack beyond what its own frames take, for the compiler's theorem to say anything |
| Code | one page of 4096 bytes for all processes, with 3568 free | 290 bytes for an empty `main`, 3467 for the worker |
| Constants and statics | none | any program with a string or a table |

- **Stack.** The compiler sets 4112 bytes aside for its own routines. The worker really uses about 1.1 KiB by its frame sizes, so it runs. But for so small a stack the compiler's theorem only says that the program may overflow at once.
- **Code.** The worker that is written in machine code has 72 bytes. The compiled one is so much larger because the prototype compiles without optimizing. Many library functions also bring in the runtime's tables, which take about 9 KB and need data. `ulink` refuses such programs.
- **AVX.** It is off in ring 3, and the compiler's routines to copy and fill memory use it. `ulink` has slower ones without.

Pages of 4 KiB, with a program's own code and constants in them, would remove the first two. The design already has those before files and drivers.
