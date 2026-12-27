# popcorn-linux

Linux programs on popcorn, up to an unmodified BusyBox with an interactive shell. **Almost none of this is proved**: not the kernel here, its boot stub, the linker, or the server but for its [pipes](#proving-the-server). It began as a prototype, to find out what the kernel needs. Now the server is being proved here, and the kernel elsewhere. The verified kernel, in the rest of this repository, is unchanged.

```
$ linux/run.sh shell
BusyBox on popcorn. Almost nothing of this is proved yet.
~ # ls | wc
        5         5        21
~ # awk 'BEGIN { printf "%.6f\n", atan2(1,1)*4 }'
3.141593
```

## Running it

This needs what the [main README](../README.md#running-it) asks for, with `./setup.sh` run first. The first build makes the fork's compiler, which took 20 minutes on four cores. After that, an image takes a few seconds.

```sh
linux/run.sh hello   # one program that calls `write` and `exit_group`
linux/run.sh pipe    # two of our own programs, joined by a pipe and then by a file
linux/busybox.sh     # fetch BusyBox's source, and build it with musl (needs `apt-get install musl-tools bzip2`)
linux/run.sh shell   # BusyBox. `exit` ends the machine, and so does Ctrl-A and then X.
linux/check.sh kernel  # check the kernel's types in a second, without Bazel. The same goes for `server`.
```

`attack` in the shell is a program that tries to do harm: it writes to the kernel, runs privileged instructions, makes popcorn's own calls, passes bad addresses, and returns from a signal with nonsense in every register.

| | |
|---|---|
| `kernel/` | the kernel. `kernel/os` is what it asks of the machine. |
| `boot/boot.S` | today's stub with page tables for each process, and vector registers in ring 3 |
| `user/os/` | the kernel's calls, as the server sees them |
| `server/` | the Linux box: one process that supervises all Linux programs in it |
| `pipes/` | the server's pipes, which are proved |
| `linker/` | links the server for a process, as `user/quick` does |
| `image.py` | puts the kernel, our stubs, the server and the files into one image |
| `programs/` | our own Linux programs, in C without a library |

## The design

One server process is a whole Linux box, and every Linux program in it is its child. `syscall` is off in ring 3, so it traps as `ud2` does. The kernel then leaves the program where it is, and the server does what was asked. The kernel knows nothing of Linux.

### Supervising

There is one idea: **a process's registers are a page, and whoever has that page decides whether the process goes on.**

- A new process has no pages and no registers, so it stands still. While it does, its maker can move pages into it and out of it.
- When the maker moves a page to the place `REGISTERS`, the child has its registers and goes on. From then on the maker can't reach its memory.
- When a supervised child traps, its maker can take that page back. So the child stands still again. The page has the number of the trap, and all registers.

So the server reads a program's memory by taking the page, looking at it and giving it back. `fork` takes each page, copies it and gives both away. Restarting a driver or debugging a program would need nothing more.

**Decided:** pages move. The first design had the maker copy to and from the child's memory through the kernel. Here pages move instead, and the server does the copying, which the owner has agreed to. That does the same, with less in the kernel: there are no lengths, no addresses that may be bad halfway through, and no page is ever in two processes.

### The calls

| `rax` | | | Why |
|---|---|---|---|
| `0x14` | spawn | a child, supervised if `rdi` isn't 0, with the handles in `rdx` and a budget of `r10` pages and `r8` slots | **Changed.** It took a program's number and up to 16 pages. Now the maker fills the child itself, so no program but the first is built into the image. |
| `0x18` | give | to child `rdi`, the page at my place `rsi`, for its place `rdx`, which may be `REGISTERS` (4096) | **New**, as above. Refused unless the child stands still. |
| `0x19` | take | from child `rdi`, the page at its place `rsi`, for my place `rdx` | **New.** `REGISTERS` works only for a supervised child, and gives 3 while that hasn't trapped yet. A server has many children, so it can't wait for one. |
| `0x1a` | stop | the supervised child `rdi`, as if it had trapped, with 33 for the trap | **New**, for Ctrl-C and `kill`: a program that only computes never traps. |
| `0x1b` | read | the serial port `rdi` | **New**, only for the first process. The whole driver is in the server, and the kernel prints nothing. This stands in for ports as a right that can be passed on. |
| `0x1c` | write | `rsi` to the serial port `rdi` | **New**, likewise |

`wait` on a child that stands still ends it, since nobody else could ever have it go on. Exit (`0`) has a status in `rdi`. Send, receive, close, connect, allocate and free are as they were, but places go up to 4095.

### Real pages

A process has 4096 places for pages, which is 16 MiB from `0x8000000` on, for its code, memory and stack alike. What the kernel keeps of that *is* the process's page tables: eight of them for each of the 64 slots, at a fixed address. An entry has the page's address, or 0. When a core runs a process, it puts those eight into its own directory, loads `cr3` again, and takes them out afterwards. Nothing is copied but the registers.

BusyBox has 940 KiB, so larger copies would have cost about 2 MiB for each turn.

The kernel's memory is still fixed. Pages come from the 94 MiB between 32 and 126 MiB, each with its own lock, and each process has a budget. The first process starts in the first of them, as the loader has left it there.

### The server

It is in Rattle, in the Rust dialect, where an overflow or a bad index panics. It has arrays of fixed size and no heap. The only unsafe code that it needs is in `user/os`, and where it says which places are its own.

It goes round all programs. A call that has to wait, such as reading an empty pipe, is just made again on the next round. A program's memory is only ever reached through pages that the server has taken, so a bad address gives `EFAULT`.

It has about 100 calls: files, folders, links, pipes, `fork`, `exec`, `wait`, signals with handlers, process groups, `mmap` and `brk`, clocks, and a terminal with line editing.

## Proving the server

The parts of the server that stand by themselves move into crates of their own, one after the other, and are proved there. The server uses each from then on.

| | Proved |
|---|---|
| [`pipes/`](pipes/src/lib.rt) | It never panics or leaves its buffer, always ends, and does what [`Steps.antt`](pipes/specs/Steps.antt) says. By `delivers` in [`Delivers.antt`](pipes/lemmas/Delivers.antt), whatever reads, writes and closings follow the opening of a pipe, the bytes that came out and then those that still wait are the bytes that went in, in order. |
| all else | nothing yet |

That is about the crate by itself. That the rest of the server uses the right pipe, and hands on the right bytes, isn't proved.

What is to be proved of the whole server, in this order:

1. **No program can end the server.** It never panics and never leaves its arrays, whatever the kernel answers and whatever is in the registers and the memory of the programs.
2. **Programs meet only where they asked to.** Take two runs of the box that differ only in what one program has in its memory and registers. The others can't tell which one they are in, unless that program makes a call that is for them: it writes to a file or a pipe, changes a folder, sends a signal, starts a program or ends.

The second one is a proposal, and its wording will change once it is a definition. It leaves out:

- **Time.** A program that computes for long, or makes many calls, slows the others down.
- **What runs out.** All programs share the tables for files, pages and processes, so one can use them up, and another sees that its call fails. It also sees process numbers, which count up.
- **The terminal**, which everyone in the box may use.
- **Permissions.** Everyone is the superuser, so any program may change any file and end any other program. The box protects what is outside it and not what is within.
- **That it is Linux.** Neither claim says that a call does what Linux's would.

## Choices, and what is missing

- **No threads and no shared mappings**, as agreed. `clone` with shared memory works only for starting a program, and then copies.
- **Programs have to be static**, and either position-independent or linked for `0x8000000` or above. The kernel has the address that programs are usually linked for. `busybox.sh` leaves the source as it is and links with `-static-pie`.
- **Sizes are fixed**: 16 programs at once, 16 MiB for each, 128 KiB of it stack, 1024 arguments, 768 files, 1 MiB for a file that isn't in the image. Stacks can't grow, as the kernel doesn't say which address a program missed.
- **Simplified**: everyone is the superuser, `Ctrl-Z` stops nothing, a handler can't see the registers that it interrupted, there are no hard links, and there is no `/proc`, so `ps` doesn't work. `getrandom` isn't fit for secrets.
- **The clock** is the processor's own count, whose speed `image.py` takes from the machine that it runs on. On another one, or with KVM, times are wrong.
- **The first core runs only the server.** The others run the programs. Otherwise the server would wait for a program's turn to end. That turn is 5 ms here, and not 50, since each of a program's calls may have to wait for one.
- **It polls**, for keys and for children, so an idle box keeps the machine busy.
- **It is slow.** In QEMU a trap into the kernel and back takes about 20 µs, half of that for loading `cr3`. A call of Linux's takes about 0.2 ms, and starting a program from the shell 0.1 s. Moving many pages with one call would help most.

## What this means for the proofs

### The theorems in `model/src/Theorems.antt`

| | |
|---|---|
| `cut_off` | Has to count a supervised child as joined to its maker, in both directions, as if by a channel. So `AreApart` needs that no maker is on one side with a supervised child on the other. |
| `as_if_alone` | False for a supervised child. For any other it should hold from the moment that it gets its registers, since its maker can't reach it from then on. What it starts with is then what it was given, and not what `spawn` says. |
| `never_runs_out`, `nothing_is_lost` | Should stay. A page moves, so the sum is the same, but now a page can be in a process as its registers. Page tables come with the slot, so they need no budget. |
| `ends_are_once` | Stays, as no new call moves an end. |
| `can_be_forgotten` | Should stay, but a process now also ends because its maker waits for it, or because its maker has ended and it was supervised. |
| `promises_hold`, `beside_any_code` | A supervised process does what its maker wants. So a promise about one needs a proof of the maker, and nothing that is proved may be supervised by code that isn't. |

`take` may say 3 because another core has the child just then. So its answer depends on more than the state, and the model has to leave that to the `Choice`.

### Below the model

- **Ring 3.** The theorem in `ring3/` is about any tables that are set up well, but the stub has one fixed set. New: that a `Space` is such a table, that it changes only while its process runs on no core, and that loading `cr3` leaves nothing of the last process behind.
- **Pages.** `Space` turns a number in a table back into a page. The proof has to say that the table owns the pages that are in it, as `Baton` does for one pointer. This is the one new piece of unsafe code that matters.
- **The gate.** Ring 3 now has x87, SSE, AVX and the base of `fs`, which the proof has as switched off. They are saved and loaded on each turn. The maker can write anything to them, so the stub has to clean what `xrstor` or `wrmsr` would trap on. `ByItself.antt` then has more registers.
- **The machine.** `IsHost` has memory up to 32 MiB, and this uses 128 MiB.
- **The end.** The kernel no longer ends after half a minute, but when the first process does. So `finishes` can only say that each core comes back from ring 3. `Session.antt` can only say that the kernel uses the serial port as the first process asks, and `never_shows_odd` is about a demo that isn't here.
- **The contracts** are left out of the copied files, since they would no longer be true. The ledger is, too. The kernel still takes the locks of all that a turn is about, and changes that at one moment, so `commit` can go back in the same places. Two things are new there. `take`'s 3 may come without the lock of the child. And `wait` may end a child and take it back in one turn, which are two turns in today's model.

The programs that are proved in `user/` start with a call that is as it was (`allocate`). But whoever starts them would have to use the new `spawn`, and give them their code as pages.
