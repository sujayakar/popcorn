# popcorn-user

This compiles Rattle programs to run in ring 3 on popcorn. What Rattle proves of a program's source is also proved of the process, next to any others, down to the boot image.

The linker of such programs, `ulink`, is proved: a process that runs what it writes makes only the calls that the program's contract allows, and only exits as that allows. There are up to three such programs in each game: init, which is the first process and is in the kernel's image, and a server and the driver for the screen, which init loads from a disk. All play a *game*: rules for what may be on their channels, for what may be written to a port, and for when init aborts. `//whole` joins that with the linker's theorem and the kernel's, so it is proved of the boot image that init never aborts, that the screen only shows what the game allows, that the disk is only read, and that the network card only sends what the game allows.

```sh
bazel build //user/...                             # check the proofs, and build the rest
bazel build //user/games:init_code                    # what ulink makes of init, as the kernel has it
bazel build //user/games:init_code --define=game=gate # the same for another game
```

| | |
|---|---|
| `os/` | the system calls, as a program sees them |
| `theory/` | what a game is, and the proof in the model that nobody can make its init abort, or write to its ports what it doesn't allow |
| `games/` | six games. Each has its rules in `games/src`, and an init that is proved to play by them. Four have a server too, which also is. Where the screen is the game's, it has the same driver, `games/console`, which is proved for any such game. In `driver`, the guest has the screen at first, and a clock says for how long. In `files` and `net` it has it for good, and the server has the disk or the network card. These two have the same rules and the same init, `games/keeper`, but for which device that is. In `boxes` there are two guests with a serial port each, and init is also proved to leave them alone |
| `ide/` | the driver for the disk, as a crate for whichever program has it. It only ever has the disk read, and only its first part |
| `ne2000/` | the driver for the network card. It only ever has the card send the frames that its caller gives it |
| `loader/` | what an init starts a program from the disk with. It reads a block of 4096 bytes at a time, compares its digest, and copies it to the new process |
| `sha256/` | that digest, proved to be SHA-256 |
| `play/` | the proof that a compiled program plays by a game's rules if its contract says so |
| `calls/` | the calls' contracts, and `IsRight`, the linker's theorem |
| `host/` | the kernel as a platform of Rattle's, for its check of a whole program |
| `turns/` | the proof that a process, turn by turn, does what Rattle's theorem says of a compiled program |
| `stubs/` | the start code, and the code of each call |
| `linked/` | the proof that a linked program with those stubs is one that `turns/` is about |
| `image/` | the step from the executable that the compiler's linker makes to the first 128 KiB of a process's memory |
| `building/` | all of that together, from the program's object to those bytes. Its contract is `IsRight` |
| `link/` | `ulink`: `building/` as a program that reads a file and writes one, with a proof of that too |
| `quick/` | the same linker without a proof, for programs that aren't verified |
| `../compiled/` | the compiled init, as constants of a crate that the kernel uses |
| `defs.bzl` | `user_program`, which is all that a program's build file needs, and `digests`, which makes constants of what `ulink` wrote |
| `disk.py` | writes the disk |

## What a program is

**Source.** A crate with a `main`, which may use `os`. No other crate of ours may declare system calls.

**System calls.** `receive`, `send`, `close`, `connect`, `spawn`, `allocate`, `put`, `start`, `wait` and `stop`, and for ports `read`, `write`, `fill`, `pour` and `split`. A new process stands still at first. `allocate` gives it a page, `put` copies some of the caller's memory there, and `start` has it run. Each is a function of `os` with types of its own, such as `Handle`, `Right` and `Refusal`. A program can receive from several handles at once, and wait for interrupt lines with them. Below that they are all alike: a call has up to six numbers, one number is its answer, and what `receive` gets goes to four words in memory. `put`, `fill` and `pour` are about 4096 bytes of the program's memory at a time. `calls/src/Rows.antt` has the table of them, with what each may ask and what may come back. These are the kernel's own calls, with its own names. Nothing is left in them of Linux's.

Exiting is no call of `os`: a program ends when its `main` returns, and that is its exit status. A program can't allocate pages for itself, or free any. A page that comes or goes while it runs would need an owner in its contracts, and there is none for that yet. So a program has the memory that it starts with. Nor can a proved program watch a child, or read what one has.

**Code.** `ulink` makes one piece of code that works at any address and starts at its first byte. Each program has 128 KiB for that. Init copies all of it from the disk to the start of the new process's memory before it starts that.

Most of the library's constants are tables that a program never reads. `ulink` puts those first and leaves them out. That it leaves out only such constants isn't proved. If a program did read one, the kernel would end it there. So the theorem still holds, as that is only about what a process does.

A program can't call functions that are generic, such as a slice's `len`. The compiler makes tables with pointers for those, and `ulink` refuses constants that have pointers.

**Memory.** A program starts with one page of 2 MiB, which has its code at the start. Behind that come its variables, and the rest is its stack, from the page's end down. Its start code calls `main`, and exits with what that returns. `ulink` refuses a program whose variables leave no room for a stack.

## The theorem

There are three steps:

1. **The contract.** Rattle checks what `main` does with its calls, as it does for the kernel.
2. **The linker.** `IsRight` in `calls/src/Goal.antt` says that the machine code only does what that contract allows. For any verified program that is proved never to panic, and any processor that the kernel supports:

   > Take a process that starts with the linked piece in its one page, zeros behind it, and gets any answers that the kernel may give. At every moment, the calls that have been answered are ones that the contract's `always` allows. And if it exits, that is with a status that its `ensures` allows after those calls.

3. **The others.** `keeps_to` in `theory/src/Keeping.antt` says that a program whose own calls are always as promised keeps its promises next to any other processes. `init_never_aborts` in `theory/src/Game.antt` takes it from there, with the model's `beside_any_code`, and the kernel's theorem goes on to the boot image.

`Lives` in `theory/src/Lives.antt` is what joins these. It is the life of one process by itself: its own steps, its calls, and any answer that they may get. It doesn't mention the kernel or other processes.

The linker's theorem rests on Rattle's own about compiled programs, `follows_once_prepared`, which is about any processor and any table of calls. That is about a process whose memory is all there from the start and which nothing interrupts. `turns/` and `linked/` close the gap: ours makes its calls by traps, and the timer may stop it at any instruction and go on later on another core.

### What is proved

- `IsRight`, as the contract of `user_building::build`. So nothing that the linker does with the program has to be trusted.
- `Exits` in `link/specs/Linking.antt`, as the contract of `ulink`'s `main`: if it exits with 0, it has read all of its input, no call failed, and what it wrote is right in that sense for the program whose object it read.
- `keeps_to`, for any program and any promises.
- `init_never_aborts` in `theory/src/Game.antt`: in any game whose programs play by its rules, init's status is 0 if it exits, next to processes that run any code.
- `obeys` in `play/src/Compiled.antt`: a compiled program plays by the rules, by its contract and `IsRight`. It is there once, for any program and any game.
- `only_tells` in the same file: all that is ever written to a port of the game is pieces that the game allows there, unless the game says that the port is free for all.
- `run_program` in `loader/`: if it says that it has started a program with some digests, each block that it copied has the one it should. `runs_one` and `all_there` in `play/src/Loading.antt` go on from there: if the disk isn't forged, the new process has the program's code and nothing else.
- `shows_only_lines`, which `//whole` checks: all of that for the image that we build. [The main README](../README.md#what-is-proved) has it.

### What isn't

- **That a program gets anything done.** If it is stuck or starved, or gives up for want of memory, that is no breach of any of this. It says what a program may do, and not that it does it.
- **That Rattle's executable does what its source is proved to do.** The last theorem has this as its one premise about Rattle, for the programs' objects and for `ulink` itself. [The main README](../README.md#the-assumption-about-rattle) has more.
- **Programs that may panic.** `IsRight` asks for a proof that the program never does.
- **Which constants `ulink` leaves out.** See above.

## What a program may need

| | The kernel has | A compiled program needs |
|---|---|---|
| Memory | up to 5 pages of 2 MiB for each process, of which a program of ours uses the first | 4112 bytes of stack beyond what its own frames take, for the compiler's theorem to say anything |
| Code and constants | the same page. The disk has 128 KiB for each program of ours | about 48 KiB for each of ours, filler included |
| Variables | the same page, which starts as zeros | any that the program has |

- **Code.** Most of it isn't the program's own. It brings all of the runtime for generic code, about 27 KiB, which the compiler's theorem asks for whether a program needs it or not. It is also compiled without optimizing.
- **Variables.** Each has to start as zeros, and no constant may hold a pointer, as a table of strings does. `ulink` refuses programs with others.
- **AVX.** It is off in ring 3, and the compiler's routines to copy and fill memory use it on Linux. For other platforms Rattle has slower ones without.
