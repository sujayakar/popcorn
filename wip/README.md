# Work in progress: proving the switch to ring 3

These are the next versions of `spec/` and `ring3/`, part way through the proof that the
kernel enters and leaves ring 3 correctly. They aren't built: `spec/` and `ring3/` remain the
checked versions until these are finished and replace them.

Proved here so far, on the model of one processor:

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

Still to do: carry the ring 3 proof's memory over to this one's, join the result with the kernel's
theorem, and adapt the modules of
`spec/src` that the old top-level theorem uses (`Around`, `Cases`, `Theorem` and others).
