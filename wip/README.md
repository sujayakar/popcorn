# Work in progress: proving the switch to ring 3

These are the next versions of `spec/` and `ring3/`, part way through the proof that the
kernel enters and leaves ring 3 correctly. They aren't built: `spec/` and `ring3/` remain the
checked versions until these are finished and replace them.

Proved here so far, on the model of one processor:

- `spec/src/Stub/Entered.antt`: `enter`, from its first instruction to the process's first, in
  ring 3 with the registers and flags its frame gives.
- `spec/src/Stub/Leaves.antt`: from any trap in ring 3, through the handler, back to the kernel.
- `ring3/src`: what a process in ring 3 can do to the machine.

Still to do: join these with each other and with the kernel's theorem, and adapt the modules of
`spec/src` that the old top-level theorem uses (`Around`, `Cases`, `Theorem` and others).
