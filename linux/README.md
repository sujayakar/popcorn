# popcorn-linux

A Linux box as a guest of popcorn's verified kernel, up to an unmodified BusyBox with an interactive shell.

```
$ linux/run.sh shell
BusyBox on popcorn. The kernel below is proved, and this box needn't be.
~ # ls | wc
        5         5        21
~ # awk 'BEGIN { printf "%.6f\n", atan2(1,1)*4 }'
3.141593
```

The box plays the [`files` game](../user/games/files). Next to it runs a proved server that keeps the disk, and on that is a secret. You are root in the box, and the box is any code to the kernel. So the theorem `only_reads_the_disk` holds, **whatever anybody does in it, and whatever is wrong with it**: the disk is never told to read the secret, nor to do anything but read, and init never aborts. [The main README](../README.md#what-is-proved) has all that this rests on.

**Nothing is proved of the box itself**: not the server, nor its linker, nor that Linux programs run in it as they do on Linux. That it can't reach out is proved, and not that it keeps its own programs apart.

## Running it

This needs what the [main README](../README.md#running-it) asks for, with `./setup.sh` run first.

```sh
linux/run.sh hello   # one program that calls `write` and `exit_group`
linux/run.sh pipe    # two of our own programs, joined by a pipe and then by a file
linux/busybox.sh     # fetch BusyBox's source, and build it with musl (needs `apt-get install musl-tools bzip2`)
linux/run.sh shell   # BusyBox. `exit` ends the machine.
linux/run.sh boxes   # BusyBox twice. The second one waits for `telnet 127.0.0.1 4445` in another terminal
linux/check.sh       # check the server's types in a second, without Bazel
```

The disk has a file for you too, which the proved server next to the box hands out. `/dev/disk` asks it, 32 bytes at a time:

```
~ # head -c 60 /dev/disk
~ # dd if=/dev/disk bs=4096 skip=4032 | wc -c   # where the secret is
```

`attack` in the shell is a program that tries to do harm: it writes to the kernel, runs privileged instructions, makes popcorn's own calls, passes bad addresses, and returns from a signal with nonsense in every register.

## Two boxes

With `boxes`, two of them run at once, in the [`boxes` game](../user/games/boxes). The first one has the terminal, and the second one the other serial port. There is no server for the disk, so `/dev/disk` is empty. A file that you write in one isn't there in the other, and `attack` in one does nothing to the other. The machine ends once both have ended.

Here the theorem is `each_box_is_on_its_own`: [each serial port sees what it would on a machine that has only that box](../README.md#two-boxes), whatever is in the two. How long things take isn't part of that. One box computing slows the other one down, and both can notice.

| | |
|---|---|
| `server/` | the Linux box: one process that watches all Linux programs in it |
| `user/os/` | the kernel's calls, as the server sees them |
| `linker/` | links the server for a process, as `user/quick` does with a program that isn't verified |
| `image.py` | makes the guest: the server's memory, with the box's files in it |
| `programs/` | our own Linux programs, in C without a library |

## The design

One server process is a whole Linux box, and every Linux program in it is its child. `syscall` is off in ring 3, so it traps as `ud2` does. The kernel then leaves the program where it is, and the server does what was asked. The kernel knows nothing of Linux.

### Watching a child

- A new process stands still. While it does, its maker can give it pages, and copy bytes to and from its memory and its registers.
- Its maker starts it, and can say then that it is watched. From then on nobody can reach what it has.
- When a watched child traps, it stands still again. Its registers say why. The kernel does nothing else about it, so none of what it does is a call of popcorn's.
- `receive` also waits for children to stand still, next to messages and lines. So the server waits for keys and for its programs with one call, and an idle box does nothing.
- `pause` has a child stand still, for Ctrl-C and `kill`: a program that only computes never traps.

Restarting a driver or debugging a program would need nothing more. The model has all of this, and the kernel is proved to do what the model says.

### The server

It is in Rattle, in the Rust dialect, where an overflow or a bad index panics. It has arrays of fixed size and no heap. The only unsafe code that it needs is in `user/os`.

A program's memory is only ever reached by the kernel's copies, which the kernel refuses if the program doesn't have it. The server keeps its own list of which 4 KiB each program has asked for, so a bad address gives `EFAULT`, as it does on Linux. But a program that touches memory of its pages for which it hasn't asked finds zeros there, where Linux would end it.

It has about 100 calls: files, folders, links, pipes, `fork`, `exec`, `wait`, signals with handlers, process groups, `mmap` and `brk`, clocks, and a terminal with line editing.

## Choices, and what is missing

- **No threads and no shared mappings.** `clone` with shared memory works only for starting a program, and then copies.
- **Programs have to be static**, and either position-independent or linked for `0x8000000` or above. The kernel has the address that programs are usually linked for. `busybox.sh` leaves the source as it is and links with `-static-pie`.
- **Sizes are fixed**: 16 programs at once, 10 MiB for each, 128 KiB of it stack, 1024 arguments, 768 files, and 3.75 MiB for all files that aren't in the image. What the box starts with has to fit in 1.3 MiB. Stacks can't grow.
- **No AVX.** Programs have x87 and SSE.
- **Simplified**: everyone is the superuser, `Ctrl-Z` stops nothing, a handler can't see the registers that it interrupted, there are no hard links, and there is no `/proc`. `getrandom` isn't fit for secrets.
- **The clock** is the processor's own count, whose speed `image.py` takes from the machine that it runs on. On another one, or with KVM, times are wrong.
