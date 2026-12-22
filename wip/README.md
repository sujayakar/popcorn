# Work in progress: proving the switch to ring 3

These are the next versions of `spec/` and `ring3/`, part way through the proof that the
kernel enters and leaves ring 3 correctly. They aren't built: `spec/` and `ring3/` remain the
checked versions until these are finished and replace them.

Proved here so far, for one processor:

- `spec/src/Stub/Entered.antt`: `enter`, from its first instruction to the process's first, in
  ring 3 with the registers and flags its frame gives.
- `spec/src/Stub/Leaves.antt`: from any trap in ring 3, through the handler, back to the kernel.
- `spec/src/Stub/Trip.antt`: the two together. From any later state in ring 3 that still traps
  to the kernel and has left the kernel's memory alone but for marks in the tables of pages, a fault or the timer brings the
  processor back to where the kernel called `enter`, with the registers a call keeps.
- `spec/src/Stub/Staying.antt`: the meeting points with `ring3/`. The state that `enter` ends in
  is one that the ring 3 proof starts from: its settings, popcorn's tables of pages
  (`Paging.antt`) and its tables of segments and gates (`Shelves.antt`). And any state in which
  ring 3 keeps the kernel's registers still traps to the kernel.
- `ring3/src`: what a process in ring 3 can do to the machine. `Window.antt` is new: page tables
  in three levels that give a program one page of 2 MiB, as popcorn's do, meet what that proof
  asks of tables.

- `spec/src/Stub/Round.antt`: the trip over the whole machine, with its store buffer, prefetched
  code, caches of translations, interrupt controller and timer. In any run whose devices send
  nothing but the timer's interrupt, from the kernel's call of `enter` on, the machine uses no
  port, traps only from ring 3, and the only way out is back to where the kernel called. The
  steps are in `Roams.antt` (ring 3), `Works.antt` and `Duties.antt` (the kernel's own code),
  `Lifts.antt` (from the processor to the machine) and `Laps.antt` (one trip).

- `spec/src/Stub/Theorem.antt`: the boot code, `boot/ring3.S`. From the loader's handoff on, the
  whole machine does no harm until it is at the kernel's first instruction, with the tables of
  pages and segments that the trip through ring 3 needs, and with nothing left in the store
  buffer (`Booted.antt`). The steps are in `Booting.antt`.

- `spec/src/Stub/Gates.antt` and `Passes.antt`: `poke` and `peek`, which the kernel calls to reach
  the window. From the call until the return the kernel gets its registers back, and only the
  window has changed. The one instruction that uses an address of the kernel's choosing is in
  `Swaps.antt`.

`spec/src/Boots.antt` now says what this version promises. The timer may interrupt a process, so
an exception is allowed in ring 3 and nowhere else. A machine that runs a process may meet an
instruction that the model leaves out, and then nothing is claimed about it. Only safety is
claimed, not that the image gets anywhere.

Still to do: join the result with the kernel's own theorem, which compiled code gets from Rattle.
