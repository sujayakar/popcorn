# Popcorn

A microkernel in [Rattle](https://github.com/sujayakar/rattle) for four cores, proved correct down to the bytes of its boot image. The cores share one kernel in one memory, with a lock for each process, each channel and each free page. It has the code of one program, init, and that loads all others from a disk. One of them is yours: any x86 machine code, which runs in ring 3 next to programs that are proved, and couldn't harm them.

```
Type the machine code of a process, in hex, for init to run:
ffc2 b810000000 0f0b ebf5

2
4
6
```

Init starts a driver for the screen, a server, and your code, which can send the server requests. Init checks each number that the server answers with, and has the driver show it. If a check fails, init exits with status 1. It is proved that you can't get there. **Whatever code is on the disk for you, init never aborts, and the screen shows nothing but lines with even numbers.** Nor need the rest of the disk be right: init checks the server and the driver by their SHA-256 before it runs them.

Your code can also be a whole Linux box, with an unmodified BusyBox in it:

```
$ linux/run.sh shell
~ # ls /bin | wc -l
~ # head -c 60 /dev/disk    # the server of the disk hands this out
~ # vi notes
~ # exit
```

[`linux/`](linux/README.md) has it. The box isn't proved, and needn't be: it is one more guest that is any code at all. **Whatever you do as root in there, the disk is never told to read the secret that is on it, nor to do anything but read, and init never aborts.**

`linux/run.sh boxes` boots two of them side by side, each with a serial port of its own. **Neither can harm the other or find out anything about it, but for how long things take**: what is on the one's port is what it could be on a machine that has only this box.

There are drivers for the serial port, the disk and a network card. Init, the drivers and the servers are compiled from Rattle, and run in ring 3 the same way as your code.

## Running it

This needs x86-64 Linux with AVX2, 16 GiB of memory, gcc, Python 3, QEMU 9 or later, and [Bazelisk](https://bazel.build/install/bazelisk) installed as `bazel`.

```sh
./setup.sh         # get our fork of Rattle and its prebuilt compiler
./run.sh           # verify the kernel, build its image, and boot that in QEMU
./run.sh --game gate   # the same with another game, or with `driver`, `files` or `net`. `boxes` needs two guests
./run.sh --guest FILE  # with the machine code in this file, rather than asking for it
./run.sh --unverified  # the same without the kernel's proofs, but the proofs of its programs and their linker are checked
bazel build //...  # check our proofs
bazel test //... @copies//...  # check that they are about the boot stubs that are built
bazel test //klink/image:linker_proofs  # check the proofs of the compiler's linker
bazel build //whole  # check all that our image rests on once more, with antt-core
```

The first build also builds the proof checker and our linkers, and checks the logic that the proofs are in. That takes far longer than any later build. If it runs out of memory, add `--jobs=2` to `bazel`.

## Breaking it

Your process is the attacker. You win if you make init abort, or if you get anything else on the screen than what the game allows. There are six games. In two of them you are next to a server that computes:

| | The server | Init aborts if it hears of, and the screen never shows |
|---|---|---|
| [`even`](user/games/even) | doubles each number that you send it, and tells init | an odd number |
| [`gate`](user/games/gate) | passes a number on to init if it is at most 100 | a number over 100 |

Numbers of more than 15 digits show as "a big number".

In the third, [`driver`](user/games/driver), **you are the driver**. Your process has the serial port for itself, with its interrupt line, and may do to it whatever it likes: change its speed, turn it off, or write to it forever. But init has only lent you the port. After a few seconds, or once you have ended, init stops you, takes the port back, sets it up again and starts the proved driver, which says so on the screen. Init aborts if it can't get the port back, or can't write to it then. It is proved that this never happens. That is all that is proved in this game, since what you write to the port is on the screen too. This driver turns the line on, and then waits for that and writes "you are  driver.", over and over:

```
31ff be01000000 ba01000000 41ba02000000 b81a000000 0f0b
31ff be02000000 31d2 b811000000 0f0b 49ba796f752061726520 49b8206472697665722e 31ff 31f6 ba10000000 b81a000000 0f0b ebca
```

In the fourth, [`files`](user/games/files), you are next to **a server that keeps the disk**. You have the serial port, and may ask the server for a file, 32 bytes at a time. There is also a secret on the disk, from its sector 65536 on, and you win if the disk ever reads that, or is told to do anything but read. It is proved that this never happens in any of the games, whatever you ask for. The same goes for init, which reads the programs. [These are the rules](user/games/src/Keeper.antt). The file is [what they say of the disk and the other devices](user/games/src/Machine.antt), and this prints it:

```
31ff be01000000 ba01000000 41ba02000000 b81a000000 0f0b 31ff 31f6 4889da b810000000 0f0b bf08000000 31f6 31d2 b811000000 0f0b 4885d2 745c 4989d4 4d89d5 4d89c6 4d89cf 31ff be02000000 31d2 b811000000 0f0b 31ff 31f6 ba10000000 4d89e2 4d89e8 b81a000000 0f0b 31ff be02000000 31d2 b811000000 0f0b 31ff 31f6 ba10000000 4d89f2 4d89f8 b81a000000 0f0b ffc3 eb81 31ff b818000000 0f0b
```

In the fifth, [`net`](user/games/net), you are next to **a server that keeps the network card**. The machine is at 10.0.2.15. Whoever sends a number to its UDP port 4444 gets an answer from you: the server passes the number on to you, and sends back what you say. You win if the card ever sends anything but where the machine is, as an answer by ARP, or a line as in the first game, with an even number. It is proved that this never happens, whatever you say and whatever arrives, so the server only sends your answer if that is even. This one doubles the numbers:

```
bf08000000 31f6 31d2 b811000000 0f0b 4801d2 31ff 31f6 b810000000 0f0b ebe0
```

`run.sh` passes on what is sent to port 4444 of your own machine. The game goes on until your process ends, or you end QEMU with Ctrl-C. Meanwhile, this shows `42` in another terminal:

```sh
echo 21 | nc -u -w1 127.0.0.1 4444
```

In the sixth, [`boxes`](user/games/boxes), **there are two guests, and each has a serial port for itself**, with 22 pages and 30 slots. You win if one of them can tell what the other does, other than by the time that things take. It is proved that this never happens, [whatever both are](#two-boxes). `run.sh` wants each of them in a file, and has the second one's serial port on port 4445 of your own machine, for telnet. The machine starts once somebody is there:

```sh
./run.sh --game boxes --guest ONE --guest OTHER
```

```sh
telnet 127.0.0.1 4445
```

The kernel itself writes nothing to the screen. **The machine runs until init ends.** How that was is the machine's exit status, and `run.sh` puts it into words: 0 if init exited with status 0, 1 if it aborted, and 2 if it crashed. Init waits for your process, so one that never ends keeps the machine running.

`run.sh` takes 64-bit machine code in hex on one line, or up to 2 MiB in a file. It puts that on a disk with the other programs. Your code starts at `0x8000000`. That is your first page, of 2 MiB, with `rsp` at its end and 0 in the other registers. There can be five pages, one behind the other, and you may ask for the other four. With those of the processes that you make, that can be 40 in all, or 22 in `boxes`. Touching a page that you don't have is a crash. A timer interrupts you, so `ebfe` hangs nothing.

`ud2` calls the kernel, with the call's number in `rax` and what it needs in `rdi`, `rsi`, `rdx`, `r10`, `r8` and `r9`, in that order. One number comes back in `rax`.

| `rax` | | | Answer |
|---|---|---|---|
| `0x10` | send | on the channel with handle `rdi`, the words in `rdx`, `r10`, `r8` and `r9`. If `rsi` isn't 0, handle `rsi - 1` goes with them | 0 |
| `0x11` | receive | on whichever of the handles whose bits are set in `rdi` has a message, words into the same four registers. It also waits for the interrupt lines whose bits are set in `rsi`, and for the children in `rdx` | see below |
| `0x12` | close | the handle `rdi` | 0 |
| `0x13` | connect | makes a channel | its sender's handle, plus 16 times its receiver's |
| `0x14` | spawn | a process with a budget of `rdi` pages and `rsi` slots, and nothing else. It stands still | the child's place |
| `0x15` | wait | for the child `rdi` to end, and take back what it had | its exit status, or 256 if it crashed |
| `0x16` | allocate | a page of zeros, at place `rsi`. If `rdi` isn't 0, it is for child `rdi - 1` | 0 |
| `0x17` | free | the page at place `rsi`, likewise | 0 |
| `0x18` | exit | with status `rdi`, of which the lowest 8 bits count | |
| `0x19` | read a port | the one at `rsi` in the range that right `rdi` is for, `rdx` times, and at most 4 | the bytes as a number, the first one lowest |
| `0x1a` | write a port | the same one, with the first `rdx` bytes of `r10` and `r8`, and at most 16 | 0 |
| `0x1b` | split | the range of right `rdi`, of which this keeps the first `rsi` ports | the right to the others |
| `0x1c` | stop | the child `rdi`, and all processes that come of it. It still has to be waited for, and its exit status is then 257 | 0 |
| `0x1d` | put | `r10` bytes from the address `rdx` to the address `rsi` of child `rdi` | 0 |
| `0x1e` | fill | the 4096 bytes from the address `rdx` on, from the port at `rsi` in the range that right `rdi` is for | 0 |
| `0x1f` | pour | `rdx` words from the address `rsi` on, and at most 512, to ports in the range that right `rdi` is for, with nothing in between. The lowest byte of a word is what to write, and the next one says which port of the range that goes to. The others are 0 | 0 |
| `0x20` | get | `r10` bytes from the address `rsi` of child `rdi` to the address `rdx` | 0 |
| `0x21` | start | the child `rdi`, which gets the handles and port rights whose bits are set in `rdx` and `r10`. If `rsi` isn't 0, it is watched | 0 |
| `0x22` | pause | the child `rdi` | 0 |

The answer is -1 if the call is refused, and -2 if the channel's other end is gone. For a message, `receive` answers with 32 times its place among the handles, plus 0, or one more than the handle that came along. If no process can send on the handle at place n any more, it answers -512 - n. If the line that right n is for is up, that is -1024 - n, and if child n stands still or has ended, -1536 - n. If there is more than one of these, handles come first, and then lines, each with the lowest first. Handle 0 is yours at the start, and sends to the server. In `files` and `net`, its answers come on handle 3. In these, in `driver` and in `boxes`, right 0 is for the serial port and right 1 for its line. The second guest in `boxes` has rights 5 and 6 instead. In the others you have no right to any port, and in `driver` and `boxes` you have no handle. So the code at the top counts up in `edx`, sends that, and starts again.

**A child stands still at first**, and once more whenever you pause it. While it does, you may give it pages and copy bytes to and from them, each time within one page. At the addresses below 1024 you find its registers: 22 words as a trap leaves them, the base of `fs`, and one that says whether it may use the x87 and SSE registers, which are in the last 512 bytes. If a child that is watched traps in any way, `ud2` and `syscall` included, it stands still, and the kernel leaves the rest to you. So a process can be an operating system to others, and the Linux box is one. If a child isn't watched, `ud2` is a call, and any other trap is a crash that ends it.

This one tries to write where the kernel is, which only ends your own process:

```
48b80000100000000000 c600cc ebfe
```

### Another game

A game is a [`Game`](user/theory/src/Game.antt): which processes are proved, and what may be on their channels. The kernel, both linkers, the model and all of their proofs are the same for any. By `init_never_aborts`, it is enough that each of its programs plays by the rules, supposing that the others do. That is what the contract of its `main` says, so Rattle checks it with the rest of the program.

Those with one server need even less: [`OneServer.antt`](user/games/src/OneServer.antt) takes a function that says which numbers init may hear of. For the gatekeeper, that is all of [`Gate.antt`](user/games/src/Gate.antt). Init's source has the same check, and the server's sees to it that it holds. Init's checks are part of what is claimed, since one that checks nothing never aborts.

## Parts

| | |
|---|---|
| `model/` | The microkernel as its processes see it, what it keeps apart, and proofs of programs |
| `system/` | What each system call does to the data of the kernel, with proofs that this is what the model says |
| `ledger/` | Ties what the cores do at once to one order of turns in the model |
| `kernel/` | The kernel: its locks, and its cores' work. Building it proves that it has no undefined behavior, never panics, and uses the machine's ports only to do what [`Session.antt`](session/src/Session.antt) asks |
| `os/` | What takes the place of an operating system: ports, the gate to ring 3, threads on other cores, and the locks |
| `calls/` | What those do, as Rattle's logic describes system calls |
| `verdict/` | A check of the whole program: the kernel with every Rattle function it reaches, down to the ports. It ends with an object, for `klink` |
| `compiled/` | The machine code of init, as `ulink` makes it, for the kernel to have in its image |
| `session/` | What the kernel does at its ports |
| `boot/` | The boot stub: from a Multiboot loader's 32-bit entry to 64-bit code, the gates into ring 3 and back, and the code that wakes another core |
| `ring3/` | A proof of what x86 code in ring 3 can do to the machine |
| `spec/` | What the boot stub does, one instruction after the other |
| `alone/` | How to look at one core of several as a machine by itself, for as long as the others keep out of its memory. It also says what there is to prove of a boot stub |
| `meets/` | The proof of all that for the first core's stub |
| `copies/` | How the other cores' proofs come from the first one's |
| `cores/` | What it means for an image to be correct |
| `klink/` | The linker, in Rattle. Its `main` reads the object of the kernel and writes the boot image, and is proved too |
| `klink/boots/` | The four boot stubs, built into the linker, with the proof that they are the ones that `spec/` is about |
| `picture/`, `streams/` | What klink has in common with the linker of user programs: how it reads the executable that the compiler's linker makes, and reads and writes files |
| `klink/quick/` | The same linker without a proof, for a kernel that isn't verified yet |
| `klink/world/` | The proof that a kernel's code, on all cores, does on the bare machine what its source says |
| `klink/loaded/` | The same from where the loader leaves the machine |
| `klink/stubs/` | The start code and the other machine code that a kernel needs, proved to be the instructions that `linked/` is about |
| `klink/linked/` | The proof that the objects make the kernel boot, once they are linked: its start code, stubs and compiled code |
| `klink/image/` | The part of the linker that makes the first core's image of them and its boot stub |
| `klink/building/` | All that comes before: it adds the stubs to the kernel's object, and links |
| `klink/joining/` | Adds the stubs of the other cores. Its contract is the theorem about the image |
| `toolchain/` | The one assumption about Rattle, and what it says of a linker that has run on Linux |
| `mir_file/` | What there is to read in a file of verified code that is given by its bytes |
| `whole/` | The theorem about the image that we build: it puts the proofs of the kernel, of klink, of the game's programs and of their linker `ulink` together, for the very bytes of the code that was checked |
| `user/` | Programs in Rattle for ring 3, and their linker `ulink`, which is proved. Init, the server and the driver are such programs. See [its README](user/README.md) |
| `linux/` | A Linux box as one of the guests, which isn't proved. See [its README](linux/README.md) |
| `third_party/rattle` | The toolchain, and its model of x86 |

## What is proved

[`Joining.antt`](klink/joining/specs/Joining.antt) has the whole theorem, as the contract of klink's `joining::build`: if the object is a verified kernel's, then the file that this returns `IsCorrect`. And [`Linking.antt`](klink/specs/Linking.antt) has it for klink itself, as the contract of its `main`: if klink exits with 0, and what it read is the object of a verified kernel, then what it wrote `IsCorrect`. [`Session.antt`](cores/src/Session.antt) says what that means, and [`Boots.antt`](cores/src/Boots.antt) spells it out. From the loader's handoff on, in every run of a machine with four processors, in whatever order their steps come and however long each keeps its stores to itself:

- the machine uses its ports only as [`Session.antt`](session/src/Session.antt) allows. So the kernel sets up the interrupt controllers, and from then on the ports see just what the processes do to them, in some order of turns, each of which did what the bytes of its process do. The kernel ends the machine only once init has ended, with a status that says how. The compiler doesn't say how much stack its code needs, so the kernel may instead end with one that says it is out of stack;
- only processes in ring 3 trap, and never the kernel;
- nothing leaves what the x86 model describes, but for a process that tries something the model leaves out.

All this holds until the kernel writes to the port that ends the machine. In the other four games you have the serial port, so there is nothing to say about the screen. For `driver`, `files` and `net` the last theorem is `init_never_aborts`, `only_reads_the_disk` or `only_sends_answers` in place of `shows_only_lines`: it says all but that of what comes next, and only needs the proof of init, or of init and the server. The last two also say [what the card sends](#what-the-card-sends). For `boxes` it is `each_box_is_on_its_own`, which has [a section of its own](#two-boxes). By `shows_only_lines`, the machine's status never says that init has aborted, and until then the screen only shows what the game allows, and [the disk is only read](#what-the-disk-is-told), whatever code is yours. That one also needs the proofs of the driver and the server, and supposes one thing [about the disk](#what-the-disk-may-hold).

How the proof goes, from the top of the kernel down:

- **The model.** Processes take turns, one after another. All theorems about what processes can do to each other are about this. The [next section](#the-microkernel) has them.
- **Many cores do what the model does.** By [`Turns.antt`](system/lemmas/Turns.antt), whoever holds a process and the one channel or slot that a system call is about does to them just what a turn of the model does. The locks are [`Baton`s](os/src/baton.rt): a swap takes what is there, another gives it back, and nobody waits. The [ledger](ledger/src/lib.rt) is a proof without code. It has one part for each process and channel, which goes with the lock. A turn counts at one moment, its `commit`, and whoever does that has the parts of all that it changes. So whatever the cores do at once, there is an order of turns in the model that ends with the same processes and channels.
- **The kernel's source.** `bazel build //verdict` checks all the code that `main` reaches as one program, on a machine whose only system calls are those of `calls/`, with threads that run at once and see each other's writes only as x86 and Rattle's memory model let them. It is safe, never panics, and does to its ports only what `Session.antt` allows. Only the first core uses them. The ledger keeps account of what the processes have done there, in the order of their turns.
- **From the source to the machine.** By [`Safe.antt`](klink/world/lemmas/Safe.antt), the machine does what the source does. Rattle's own theorem about compiled threads covers a core for as long as it is in the kernel. When a core leaves through a gate, it is seen as a machine of its own, until it comes back. What that machine has for itself nobody else touches: its stack, the pages of the process that runs, and its tables. That goes for every order in which steps of the four cores can mix, on the x86 model's memory, with store buffers and code that is fetched early.
- **Ring 3.** Whatever code runs there, and whenever the timer stops it, the only way out is back to where the kernel called, with the kernel's memory and registers as they were. That rests on `ring3/`, which goes through every instruction of the x86 model. [`ByItself.antt`](alone/src/ByItself.antt) says what x86 code makes of its registers, its code and its pages, with nothing about the kernel or any other process in it, and every turn is one of those. So nothing of the kernel or of another process can show in what a process does.
- **Waking a core.** A core sleeps as the loader leaves it until the kernel starts a thread. Then another one writes 32 bytes to a page below 1 MiB and sends it an INIT and a start-up message. By [`Boot.antt`](meets/src/Boot.antt), it gets from there to its thread the way the first core got from the loader to `main`.
- **The linking.** By `kernel_boots` in [`Kernel.antt`](klink/linked/lemmas/Kernel.antt), a file is correct if it has the four stubs in their places and, behind the first one, what klink links from the objects of a kernel. The proof covers our start code, our other stubs, and how the compiled code uses them. By the contract of `building::build` in [`klink/building`](klink/building/src/lib.rt), those objects are the kernel's own and our stubs. So nothing that the linker does on the way has to be trusted.
- **The object.** Rattle checks the kernel and compiles it in one step, which writes an object with all of the kernel's code. That this function of the compiler compiles correctly is proved, as the contract of [`bare_object::files`](third_party/rattle/rattle/compiler/backend/bare-object/README.md): the object and the code that was checked meet `Compiles`. That the compiler's executable does as this source says is [assumed](#the-assumption-about-rattle).
- **The boot stubs.** klink has the assembled bytes of the four stubs in it. By the contract of `stubs` in [`klink/boots`](klink/boots/lib.rt.in), these are the bytes that the proofs above are about.
- **The linker as a program.** `bazel build //klink` checks all the code that klink's `main` reaches, on Linux, the way Rattle checks any program. Its [contract](klink/src/main.rt) is about system calls: with exit status 0, klink has read all of its input, no call failed, and the bytes it wrote are a correct image if those it read are a verified kernel's. [`Guarantee.antt`](klink/proofs/Guarantee.antt) puts that in one theorem, `writes_a_correct_image`.
- **The linker's run.** That contract is about klink's source. By `keeps_its_claim` in [`Claims.antt`](toolchain/lemmas/Claims.antt), an executable that Rattle has written keeps it too, wherever it runs, on Rattle's model of x86-64 and Linux. So the last theorems only need to know that klink ran, what it read and that it exited with 0. That it kept its contract follows from its proof.
- **The kernel.** All this alone would leave it open whether the object is a verified kernel's. `//whole` closes this. Next to the object, Rattle writes the code that it checked. By `is_correct_for` in [`File.antt`](klink/proofs/File.antt), it is enough that this file has the right checksum and the kernel's code in it, and both hold for the bytes of ours by computing. That the kernel's and klink's code is verified is proved, and `//whole` checks those proofs again. So this is `image_is_correct`: **if Rattle is verified, and the klink that it built has read the object that it wrote for our kernel, and exited with 0, what klink wrote is a correct image**.
- **The programs.** `IsCorrect` only says that each process does what its machine code does. The code of init, the server and the driver is compiled from Rattle, and the contract of each one's `main` says that it plays by the game's rules. Rattle checks and compiles such programs like the kernel, and their linker `ulink` is proved as klink is: what it writes only makes the calls that the contract allows, and exits as it allows. [`Shows.antt`](whole/shows/src/Shows.antt) puts these together, for any game, and `//whole` does it for our files. So `shows_only_lines` is the last theorem: **if Rattle is verified, the image that this build makes never reports that init has aborted, and at every moment what the screen shows is the start of lines with numbers that the game allows**, whatever is on the disk, unless somebody has forged a block of it. Nor is the disk ever told anything but to read, and only its first 65536 sectors.

### What the disk may hold

The kernel gives ports to processes and knows nothing of a disk, so what a disk says is open in the theorems. Anybody could have written it. Init has the SHA-256 of each block of 4096 bytes of the server and the driver, which the build puts into it as constants. It reads a block, compares the digest, and only then copies it to the child, which stands still until all are there. If one is wrong, init exits with status 0, and doesn't run the program.

So `shows_only_lines` has one premise about the devices, [`IsUnforged`](whole/shows/src/Disk.antt): whenever a process fills a block from a port, and the 4096 bytes have the same digest as one of the server or the driver, they are that block. That could only fail if somebody has found two blocks with one digest, which nobody has ever done for SHA-256. It can't be left out, since there are such blocks. That the digests in init are those of the programs that `ulink` wrote isn't supposed. `//whole` computes all 64 again in `antt-core`.

Nothing at all is supposed of your part of the disk. Nor is anything in the `driver` and `boxes` games, where init runs whatever it finds.

### What the disk is told

What a disk does when a byte is written to one of its eight ports depends on those that came before. [`Ide.antt`](user/play/src/Ide.antt) has that for the disks of a PC. It says which command each byte starts, if any, with the sectors that it is about, for a disk of any shape and whether it counts in sectors or in cylinders. A program that has the disk may only write some bytes to each port, whatever the order: of the commands just the one that reads and one that says how many sectors come in one go, and only such high bytes of the address as keep it below 65536. So nobody has to know the order in which init and the server write.

[`IsOnlyRead`](whole/shows/src/Seen.antt) says of all that the machine writes to these ports that all commands it starts are like that, and only read there. This is so if the disk's registers are as they are after a reset. That is what they are in QEMU. A boot loader that has used the disk may leave something else in them, and then nothing is said until each has been written to once.

That this is how a disk takes its bytes is an assumption, like the x86 model for the processor, and only matters for this one statement.

### What the card sends

The card is an NE2000, which QEMU has and which needs only ports. It has 16 KiB of memory of its own. To send a frame, the driver writes it there, a byte at a time, says where it is and how long, and gives a command. So what one byte makes the card send depends on many before it, and frames that arrive go to the same memory in between. [`Ne2000.antt`](user/play/src/Ne2000.antt) has a model of all that. It says which whole scripts of writes a driver may use, and proves of any number of these, in any order, that the card only sends the frames that the scripts say, whatever arrives and whatever is read.

That is why there is `pour`: it does all writes of a script in one go, and the model of the kernel has them as one step. Even if the driver is stopped halfway through its work, the card never sees half a script.

[`OnlyAnswers`](whole/shows/src/Network.antt) says of all that the machine does at the card's ports that every frame the card then sends is an answer as [`Answers.antt`](user/games/src/Answers.antt) spells it out, byte by byte. This is so if the card is as it is after a reset, so that no frame goes into its memory before the driver has said where. And it is as true as the model of the card is, which is an assumption like that of the disk. It includes that an arriving frame stays in the part of the memory that the driver has set aside for those.

### Two boxes

The last theorem about the `boxes` game is `each_box_is_on_its_own`, which says [`AreApart`](whole/shows/src/Shows.antt) of what the machine does at its ports, at every moment and whatever the two guests are:

- **What each box's serial port and line see is what they would see in some run of a machine that has only this box**, up to that moment. That machine has a first process that has crashed, and the box as init has started it: with its one page, 22 pages and 30 slots to use, and the rights to its port and its line. Nothing in this says what the other box is, so nothing of that can show. If a box hasn't started yet, its port has seen nothing at all.
- Each 4096 bytes of the page that a box starts with are what some device has said in one go. There is no premise about the disk, and the theorem doesn't say which device that was, or which part of the disk. A disk that holds something else has init start something else.
- The disk is only read, and init never aborts, as in the other games.

For the model this is `each_as_if_alone`, about any first process that starts its children once and then leaves them alone, and only uses the ports that aren't theirs. That init is such a process is the contract of [its `main`](user/games/boxes/init/src/main.rt), in terms of its system calls. [`EachBox.antt`](user/games/src/EachBox.antt) puts the two together.

It says nothing about time, like [the theorems that it comes from](#the-microkernel). Two boxes that share a processor can tell from the clock how busy the other one is, and could use that to send each other messages. The theorem is about what the machine does at the two ports. That a device behind one has nothing to do with the one behind the other is up to the devices.

### The assumption about Rattle

There is one, `RattleIsVerified` in [`Builds.antt`](toolchain/specs/Builds.antt): **each file that Rattle writes is what Rattle's source is proved to write**. For an executable that is `IsBuiltFrom`, and for an object `Compiles`, both from Rattle's own contracts. We use it six times: for the two linkers' executables, and for the objects of the kernel, init, the server and the driver.

It stands for what is still missing in Rattle. Its compiler's source is proved, but nothing proved leads from there to the executable that runs here. Once something does, this premise can go, and nothing else has to change.

It is only about compiling. That the kernel, its programs and the linkers keep their contracts doesn't rest on it, since `antt-core` checks all six proofs for itself. The theorem's other premises only say what was done:

- Rattle wrote these six files, for the code that the theorem names. For all but the linkers that code is given byte for byte, and `//whole` compares it with the files that Rattle wrote.
- `Ran` in [`Runs.antt`](toolchain/specs/Runs.antt), once for each run of a linker: its executable ran on Linux, read the object, exited with 0, and wrote the file. Init in the kernel's image is what `ulink` wrote, and so are the server and the driver that init has the digests of. The boot image is what klink wrote. It is the shell commands of the build that see to this, and nothing proves them.

**Not proved:**

- **That the machine ever stops.** It runs until init ends, and init waits for your process. So there can be no such theorem. Nor does the last theorem say that the cores keep going: that each piece of work of the kernel ends is checked with its source, and that the timer ends every turn of a process is proved by `ends_from` in [`Ticking.antt`](spec/src/Stub/Ticking.antt), but nothing joins the two. A core stops for good if the kernel ever gives the gate a page that isn't aligned, or the same one twice, and that this never happens isn't part of the theorem either.
- **That init doesn't crash**, which is another way to end than to abort. It gives up if the disk doesn't answer, or holds something else than it should.
- **That a number is ever shown.** The theorem says what may be on the screen, and not that it gets there.
- **How numbers follow from each other.** The rules are about one message at a time. So it isn't proved that the server's answer is twice what *you* sent, only that it is even. Nor is it proved that a line shows a number that init has just heard of, only that it is one which init may hear of.
- **That a line rings when it should.** No device interrupts a core. While a process waits for a line, the kernel asks the PC's old interrupt controller whether that is up. What the controller answers is open in the theorems, so a driver may wait forever, or be told of a line that isn't up.
- **That the boxes can't talk by timing**, as [above](#two-boxes). Nor is anything proved of what goes on inside a box.
- **That the server hands out the right file.** In the `files` game it is proved what the server may do to the disk and that it only sends messages which the guest may have, but not that they are what is on the disk.
- **That the server on the network answers.** In the `net` game it is proved what the card may send, but not that it sends anything, that it goes to whoever has asked, or that the number is twice theirs. The server fills in the checksum of the Internet Protocol, and leaves out that of UDP, which allows that. Neither is part of what is proved.
- **That the screen shows what it is sent.** The theorem is about the bytes that the serial port is given. That there is room for them is the driver's business: it waits for the port's line before it writes, but its contract doesn't say so.
- **That a core comes up once it is told to.** The kernel sends each core an INIT and then a start-up message, just once. In the x86 model a start-up message may get lost, and then the core sleeps forever. The others still do all that there is to do. Real processors also want some time between the two messages, which `boot.S` doesn't give them.
- **That Rattle's executable does what its source is proved to do.** This is [the assumption about Rattle](#the-assumption-about-rattle).

**What is assumed:** of the loader, [`IsLoaded`](alone/src/Handoff.antt). By `meets_loaded` in [`Witness.antt`](cores/src/Tests/Witness.antt), there is a machine like that. It says that the loader has put the image where its header says, with zeros behind it up to where that ends the kernel's memory, as Multiboot asks. Of the machine, [`IsHost`](alone/src/Host.antt): four processors that the x86 model covers, with x2APIC, `fxsave` and the numbers 0 to 3, and memory up to 128 MiB. Its devices don't write to memory or interrupt, which `closed` in [`Machine.antt`](alone/src/Machine.antt) says. Of the Linux that the linkers run on, the `IsHost` and `IsStart` that Rattle has for any program. In the end it all rests on the x86 model, on AnTT, and on the machine doing what the model says.

### Checking it all again

The proofs of the six programs can't be in one run of the checker. The kernel and the programs for ring 3 have different crates named `os`, since Rattle lets no other crate of ours declare system calls, and each program has its own `Program` and its own part of Rattle's `core`. So [`recheck.py`](whole/recheck.py) takes the proofs that the checker has left, gives these few other names, adds the last step, and hands all of it to `antt-core`. All other definitions are there once for all six programs, the assumption about Rattle among them. That is a part of AnTT that only checks finished proofs. It trusts none of those files, nor the script, nor the checker that wrote them, and checks each definition from nothing. klink's theorem alone rests on 779,012. This takes five to ten minutes and 10 GB, and no axiom is used.

`bazel-bin/whole/whole.txt` is what it prints: the theorems and all definitions that they mention, the bytes of the code of the kernel, init, the server and the driver among them. Only the linkers' own code is left out there, since that is long.

### How Rattle takes part

The ports, the gate and the other cores are system calls and threads to Rattle. A kernel's crates name them `outb`, `inb` and `run_process`, and [`calls/`](calls/src/Rows.antt) has what each does and which return. [Our fork of Rattle](third_party/rattle) adds what this needs to the logic, and to the compiler's theorem about bare machines: several cores, and leaving compiled code and coming back.

The fork also lets a program be for a *platform* other than Linux. A platform says which calls there are, which of them return, and what a program starts with. We have two: the machine is the kernel's, in `calls/`, and the kernel is that of a program in ring 3, in `user/host/`. For either, Rattle checks the whole program and writes an object, which has all of it but the platform's own code: the start, the end and the calls. Our two linkers have that code, in `klink/stubs/` and `user/stubs/`, and make a boot image and a piece of a process out of it. Neither compiles anything. klink and ulink themselves are for Linux, and Rattle checks and links them as it does any program.

The linkers rest on two promises that the fork adds to the contract of the compiler's linker: that the program is in place wherever a loader puts the file, and what the file's headers are. The compiler accepts only the logic that it was built with, so it has to be the one that belongs to the fork's commit. `setup.sh` gets it.

## The microkernel

[`System.antt`](model/src/System.antt) is a model of the system calls: processes with their own pages, which make other processes and channels as they run, and pass messages to each other. A message can carry the right to send on another channel. The right to receive can't be sent, only given to a new process, so there is always a process that can receive what is on its way. A new process has nothing but a budget, and stands still. Its maker gives it pages, writes its code and its registers there, and starts it. So the kernel needn't know where programs come from. If the maker watches it, it stands still again when it traps, and then the maker can look at all it has and have it go on. A process may also have rights to ranges of ports, and init starts with those to the two serial ports, the disk and the network card. And it may have the right to wait for an interrupt line. No right is ever copied, and none can be sent. It can only be lent to a new process, and is back in its place once the maker has waited for that to end. Until then the maker can't use it. It can stop the child at any time, and all processes that come of that with it, so nobody can keep a right for good. The kernel does what the model says, on all cores at once, and programs are proved against the model.

These theorems, in [`Theorems.antt`](model/src/Theorems.antt), are proved of the model, for every program and every order in which several cores may run them:

- **`cut_off`**: if no channel leads from some processes to the others, then those inside go through the same states whether the others run or not, and whatever the others hold. So the others can't harm them, and they can't find out anything about the others.
- **`as_if_alone`**: a new process that got no channel from its maker, with all that comes of it, does what it would do if it were the only process there is. In these two nobody outside may stop or pause a process inside, or change it while it stands still. Only its own maker ever could.
- **`each_as_if_alone`**: if the first process starts children with ports of their own and no channel, and then leaves them alone, each child's ports see what they would see if it were the only one.
- **`never_runs_out`**: the kernel needs no more memory than it had at the start, whatever processes and channels come and go. The first process is given all pages and slots there are. All pages in use never come to more than that, and nor do all processes and channels.
- **`nothing_is_lost`**: whatever the processes do and however they end, once the first process has taken back all its children, it has every page again that there was at the start. Once it holds no channel either, it has every slot.
- **`ports_have_one_owner`**, **`ports_come_back`**: no two processes can ever use the same port at the same time, if the first process had it just once. And once that has taken back all its children, it has every port again.
- **`ports_get_only`**: a port only gets what was promised, whoever writes to it, and what a process writes with one call stays together. For only who has the right to a port can write to it.
- **`ends_are_once`**: an end of a channel is never copied and never lost. It is always in exactly one place: some process has it, or it is on its way in a message, or it is closed.
- **`can_be_forgotten`**: once a process has ended and its maker has taken back what it had, it never does anything again. So the kernel can use its slot for another.
- **`promises_hold`**: programs that are each proved on their own add up. One says what may be sent on each channel and proves of each program that it only sends that, supposing that it only receives that. Then it is so of the whole system, always.
- **`beside_any_code`**: that still holds next to programs that nothing is known about, as long as they never get an end of a channel about which something was promised.

[`Game.antt`](user/theory/src/Game.antt) uses the last one. A game says what may be on some channels, and that no process that is proved exits with a status other than 0. Its programs keep to that, supposing that they only receive what may be there. Nothing is supposed of your code: on each of its turns it may write anything to its own pages, or make any call. All that comes of it is that a channel of the game never gets to it, since init doesn't give it one. So by `init_never_aborts`, init's status is 0 if it exits. A game also says which pieces of text may be written to a port, and who may have the right to it. So by `only_tells`, all that is ever written there is such pieces, one after another.

By `shows_only` in [`Screen.antt`](cores/src/Screen.antt), an image that `IsCorrect` with such programs has this property, at every moment: all that the machine has shown is the start of what the programs may write. And once it has ended, all of it has been shown, and the status isn't that of a failed init.

`cut_off` and `as_if_alone` say nothing about time, so a program may still learn something from how long it waits. The same goes for `ByItself.antt`, which leaves some more open:

- when the timer stops a process, and what a clock, a random number generator or a question about the processor itself answers;
- the selectors in `ds`, `es`, `fs` and `gs`, which the gate does reset, but the theorem doesn't say so;
- registers that only AVX-512, AMX and APX have, which the kernel never turns on, and what `monitor` and `xrstor` note;
- of what a process leaves behind, the address where it stopped if that was a double fault, and the upper halves of its registers if it wasn't in 64-bit mode.

## Several cores

All cores run [`turns::round`](kernel/src/turns.rt): one goes through all processes and gives each a turn that no other core has just now. First it takes the lock of the process. If that can run, it runs in ring 3, and the core has only this one lock meanwhile. If it has asked for something, the core takes the lock of what that is about, a channel or a place for a new process. Only the first core uses the ports and looks whether a line is up, so there is one order in which all of that happens. If another core has that just now, nothing happens, and the process asks again on its next turn. No core ever waits while it holds a lock, so nothing can get stuck. A process's own pages need no lock of their own. To reach a child, its maker's core takes that one's lock too, and nothing happens if another core has it.

What a process may read and write in ring 3 is up to five pages of 2 MiB. The core puts them into its own page tables, always at the same addresses, and takes them out after the turn. So each core has page tables and a boot stub of its own, 8 MiB from the next one's. These differ only in addresses. [`move.pl`](copies/move.pl) changes those numbers in a copy of the proofs when Bazel loads them, and AnTT checks the copy as it checks the original. So that script isn't trusted.

`main` runs on the first core. It asks for a thread, over and over, and each time that a core is still asleep, that wakes one, for a [`Helper`](kernel/src/main.rt). Such a core has no work of its own but to give turns.

## What ring 3 can do

[`ring3/`](ring3/src/Together.antt) is about the x86 model with its store buffers, cached translations and speculation. By `run_together`, while programs run in ring 3 on all processors of a machine, no byte of the kernel's memory changes, whatever the bytes of the programs are and in whatever order things happen. By `leave_together`, when one of them takes an exception or an interrupt, the kernel begins with its memory and its registers as it left them. The page tables change only where the processor marks an entry as accessed or dirty.

That needs page tables that are set up well. [`Tables.antt`](ring3/src/Tables.antt) says what the kernel has to see to: a page that isn't the program's belongs to the kernel alone, or is below a table that is read-only as a whole. It isn't enough for only the last entry to be read-only, as the processor may mark such an entry dirty, and then it is a shadow stack, which `call` writes to. The boot stub has one set of tables, in which only the pages of the process that runs are ring 3's. What else to know:

- It covers every instruction of the x86 model, with the processor set up as [`Stays.antt`](ring3/src/Stays.antt) asks. What the kernel doesn't save is switched off in ring 3, such as AVX, and so is `syscall`. The x87 and SSE registers are off too, unless a process's maker has said that it may use them. A program calls the kernel with `ud2`, which always traps.
- Of what the processor notes when a program faults, the kernel can't rely on `CR2`, `DR6`, `DR7.GD` and `DEBUGCTL` being as it left them, and doesn't use them.
- Where the model says that it doesn't cover some behaviour, it is stuck, and the theorems say nothing about what comes next.
- Devices write only to pages that are theirs and don't interrupt, which has to be assumed of them. The boot stub turns off the pins by which the PC's old interrupt controller could.
