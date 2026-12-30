# From a multiboot loader's 32-bit entry to the kernel's 64-bit one, and from there to ring 3 and back.
#
# The cores share one kernel, and each has a copy of this stub, in memory of its own: 8 MiB that start at `REGION`,
# with the core's tables, its stack, and the registers of the process that it runs. The loader starts the first core,
# which goes on to the kernel's `main`. It wakes another one when the kernel starts a thread, and that runs the thread.
#
# The tables that this loads are in the image already. klink lays out the kernel behind the last core's region. Its .bss has
# the pages for processes, and the loader makes that zeros.
#
# At the jump to the kernel's entry:
#   - long mode, ring 0, interrupts off, and memory mapped to itself, all of it writable and executable, but for the
#     windows of the other cores (TODO: map each segment with its own rights)
#   - SSE and AVX are on, which Rattle's code uses freely
#   - rbx and rsp have the stack's lowest address and its top
# A trap in ring 0 prints its number and address to the first serial port, and ends QEMU.

# The assembler gets `REGION`, a multiple of 8 MiB, by --defsym.
.set CORES, 4                           # More than that stay asleep.
.set COM, 0x3f8
.set BASE, REGION + 0x100000
.set LONG_MODE, 0x80
.set IDT, 0x600
.set TRAPS, 0x820
.set BEGIN, 0xb00
.set ERASE, 0xb80                       # Where `erased` goes on
.set ENTERS, 0xe00                      # Where `enter` goes on
.set ENTER, 0xe80
.set START, 0xf00                       # Where a core goes on that another one woke
.set TABLES, 0x1000
.set MORE, 0x4000                       # More code
.set RUN, MORE
.set BACK, MORE + 0x120
.set RESERVE, MORE + 0x180
.set RELEASE, MORE + 0x200
.set AWAY, MORE + 0x220
.set PARK, MORE + 0x240
.set ADOPT, MORE + 0x280
.set LAUNCH, MORE + 0x300
.set CHECK, MORE + 0x600                # Where `run` starts
.set DOORS, MORE + 0x1f00                # klink's stubs know these: a kernel goes through them.
.set OWN, MORE + 0x1f80                  # What a core notes for itself
.set PAYLOAD, 0x6000                    # klink knows this too,
.set ENTRY_SLOT, 0x100                  # and this.
.set TRAMPOLINES, 0x8000                # Where the cores wake up, each in a page of its own
.set STACK_SIZE, 0x1f0000
.set STACKS, 0x400000                   # Where the first core's is
.set STACK_BOTTOM, REGION + STACKS
.set STACK_TOP, STACK_BOTTOM + STACK_SIZE
.set WINDOW, REGION + 0x600000          # The registers of the process that runs.
.set PROCESS, WINDOW                    # First those that `leave` stores and a trap pushes,
.set PROCESS_END, PROCESS + 22 * 8      # from here down.
.set THREAD, PROCESS + 22 * 8           # Then where its thread-local data starts, which is the base of `fs`,
.set HAS_VECTORS, PROCESS + 23 * 8      # and whether it may use the x87 and SSE, which it may not if this is 0.
.set VECTOR_STATE, WINDOW + 512         # Its x87 and SSE registers, as `fxsave` has them
.set IMAGE, 1024                        # All of this, in bytes
.set PAGE, 0x200000
.set KERNEL_END, 0x8000000              # The kernel's memory goes from the end of the last region to here.
.set VIRTUAL, 0x8000000                 # Ring 3 has its pages from here on, and nothing else.
.set PAGES, 5                           # It has at most so many.
.set PROTECTION, 0x80010033             # What cr0 has: PG, WP, NE, ET, MP and PE,
.set SWITCHED, 8                        # and TS, with which any use of the x87, SSE or AVX is a trap
.set CONTROL, 0x620                     # What cr4 has: PAE, OSFXSR and OSXMMEXCPT,
.set EXTENDED, 0x40000                  # and OSXSAVE, without which there is no AVX
.set KERNEL, WINDOW - 8 * 8             # The kernel's own, right below the window
.set VECTORS, 33                        # The processor's own, and the timer's
.set PERIOD, 50000000                   # Between two interrupts of the timer: 50 ms if its clock has 1 GHz, as QEMU's
.set DEBUG_EXIT, 0xf4
.set TRAP_STATUS, 0x7f

.text
.code32
header:
    .set FLAGS, 0x10000                 # The addresses below are valid, so this needs no ELF32.
    .long 0x1badb002, FLAGS, -(0x1badb002 + FLAGS)
    .long header, BASE, 0, KERNEL_END, begin # The zero means the whole file. From there on the loader makes it zeros.

start:
    cld
    movl $pml4, %eax
    movl %eax, %cr3
    # Set each register outright, since the loader promises nothing of the bits that aren't named here.
    movl $0x40620, %eax                 # PAE, OSFXSR, OSXMMEXCPT, OSXSAVE
    movl %eax, %cr4
    movl $0xc0000080, %ecx              # EFER
    movl $0, %edx
    movl $0x100, %eax                   # LME
    wrmsr
    movl $0x277, %ecx                   # PAT: the values after a reset
    movl $0x00070406, %edx
    movl %edx, %eax
    wrmsr
    movl $PROTECTION, %eax
    movl %eax, %cr0
    movl $0, %esp                       # Or the jump may have its upper half to clear.
    lgdt gdt_pointer
    ljmp $8, $long_mode

.org LONG_MODE
.code64
long_mode:
    movl $16, %eax
    movl %eax, %ds
    movl %eax, %es
    movl %eax, %ss
    movl $0, %eax
    movl %eax, %fs
    movl %eax, %gs
    lidt idt_pointer(%rip)

    movl $0, %ecx                       # XCR0: x87, SSE and AVX
    movl $0, %edx
    movl $7, %eax
    xsetbv
    ldmxcsr default_mxcsr(%rip)

    movl $default_flags, %esp
    cmpl %esp, %esp                     # So the proof has fewer old flags to consider.
    popfq
    movl $STACK_BOTTOM, %ebx
    movl $STACK_TOP, %esp
    movl $0, %eax                       # No local descriptors
    lldt %ax
    movl $TASK, %eax
    ltr %ax
    movl entry_slot(%rip), %ebp
    jmp *%rbp

.balign 8, 0
default_mxcsr: .long 0x1f80             # Mask every exception, and round to nearest.
.balign 8, 0
default_flags: .quad 2                  # None. That bit is always set.
.org ENTRY_SLOT
entry_slot: .long BASE + ADOPT          # In the first copy, klink puts the kernel's entry here.

.balign 8, 0
gdt:                                    # Both are marked as accessed, so loading them writes nothing.
    .quad 0
    .quad 0x00af9b000000ffff            # Ring 0 code, 64-bit
    .quad 0x00cf93000000ffff            # Ring 0 data
    .quad 0x00cff3000000ffff            # Ring 3 data
    .quad 0x00affb000000ffff            # Ring 3 code, 64-bit
    .quad 0x0000890000000065 + ((task - header) << 16) + ((BASE >> 16 & 0xff) << 32) + (BASE >> 24 << 56)
    .quad 0
.set USER_DATA, 0x1b
.set USER_CODE, 0x23
.set TASK, 0x28
# Each table's address is aligned, so that the processor reads it in one piece. That leaves few
# orders to consider in the proof.
    .fill 6, 1, 0
gdt_pointer:
    .word 7 * 8 - 1
    .long gdt
    .fill 2, 1, 0
idt_pointer:
    .word VECTORS * 16 - 1
    .quad idt

# A trap from ring 3 pushes to the top of the process's registers. That address is aligned here, too.
.balign 8, 0
    .long 0
task:
    .long 0
    .quad PROCESS_END
    .fill 0x66 - 12, 1, 0                # It ends before the map of IO ports, so ring 3 has none.

# An interrupt gate for each vector, which ring 3 can't ask for with an instruction. There is none for
# vector 1, as `int1` could use one all the same. So what would trap there traps at vector 13.
.org IDT
idt:
.set i, 0
.rept VECTORS
    .if i == 1
    .quad 0
    .else
    .word TRAPS + 16 * i, 8, 0x8e00, BASE >> 16
    .endif
    .quad 0
    .set i, i + 1
.endr

# Each entry leaves an error code, real or not, and then the vector.
.macro trap vector
    .balign 16
    .if \vector == 8 || (\vector >= 10 && \vector <= 14) || \vector == 17 || \vector == 21 || \vector == 29 || \vector == 30
    .else
    pushq $0
    .endif
    pushq $\vector
    jmp trapped
.endm

.org TRAPS
.altmacro
.set i, 0
.rept VECTORS
    trap %i
    .set i, i + 1
.endr
.noaltmacro

trapped:
    cmpq $PROCESS + 15 * 8, %rsp        # Only a trap from ring 3 leaves it there.
    je leave

report_trap:
    leaq trap_text(%rip), %rsi
    call print
    movq (%rsp), %rbx
    call print_hex
    leaq at_text(%rip), %rsi
    call print
    movq 16(%rsp), %rbx
    call print_hex
    leaq end_text(%rip), %rsi
    call print
    movl $TRAP_STATUS, %eax
    movw $DEBUG_EXIT, %dx
    outb %al, %dx
1:  cli
    hlt
    jmp 1b

# Prints the text at rsi, which ends with a zero.
print:
    lodsb
    testb %al, %al
    jz 1f
    call send
    jmp print
1:  ret

# Prints rbx.
print_hex:
    movl $16, %ecx
1:  rolq $4, %rbx
    movl %ebx, %eax
    andl $15, %eax
    leaq digits(%rip), %rdi
    movb (%rdi, %rax), %al
    call send
    decl %ecx
    jnz 1b
    ret

send:
    movb %al, %ah
    movw $(COM + 5), %dx
1:  inb %dx, %al
    testb $0x20, %al
    jz 1b
    movb %ah, %al
    movw $COM, %dx
    outb %al, %dx
    ret

trap_text: .asciz "\ntrap "
at_text: .asciz " at "
end_text: .asciz "\n"
digits: .ascii "0123456789abcdef"

# Turns the processor's own interrupt controller on, in x2APIC mode, so that its registers are all here. Its timer
# interrupts again and again. Devices don't: this ignores the pins that they may be wired to. The loader has turned
# interrupts off.
.macro set_msr number, value
    movl $\number, %ecx
    movl $\value, %eax
    wrmsr
.endm

.org BEGIN
.code32
.globl begin
begin:
    movl $0x1b, %ecx                    # Its address, which stays
    rdmsr
    orl $0xc00, %eax
    movl $0, %edx
    wrmsr
    set_msr 0x837, 0x10000              # Errors, which are not to interrupt
    set_msr 0x835, 0x10000              # LINT0, which the 8259 may be wired to
    set_msr 0x836, 0x10000              # LINT1
    set_msr 0x80f, 0x1ff                # On. A spurious interrupt would have vector 255.
    set_msr 0x83e, 0xb                  # Count each tick of its clock,
    set_msr 0x832, 0x20020              # interrupt as vector 32, periodically,
    set_msr 0x838, PERIOD               # and start.
    jmp start
.code64

# Runs the process in the window until it traps, and goes on at rcx. The registers that a function must keep are then as
# they were.
#
# Its registers may hold anything here. What `iretq` would trap on is replaced. rax and rdx have what is to be in cr4 and
# cr0 for it.
.org ERASE + 0x40
cleared:
    movq %rax, %cr4                     # This waits for the kernel's own stores, too.
    movq %rdx, %cr0
    movq %cr3, %rax                     # Forget the last process's pages.
    movq %rax, %cr3
    movq %rcx, KERNEL
    movq %rsp, KERNEL + 8
    movq %rbx, KERNEL + 16
    movq %rbp, KERNEL + 24
    movq %r12, KERNEL + 32
    movq %r13, KERNEL + 40
    movq %r14, KERNEL + 48
    movq %r15, KERNEL + 56

    movl PROCESS + 17 * 8, %eax         # So its code is below 4 GiB.
    movq %rax, PROCESS + 17 * 8
    movq $USER_CODE, PROCESS + 18 * 8
    movl PROCESS + 19 * 8, %eax
    andl $0xcd5, %eax                   # The flags that a program may change
    orl $0x202, %eax                    # The timer may interrupt it.
    movq %rax, PROCESS + 19 * 8
    movq $USER_DATA, PROCESS + 21 * 8

    movq PROCESS + 0 * 8, %r15
    movq PROCESS + 1 * 8, %r14
    movq PROCESS + 2 * 8, %r13
    movq PROCESS + 3 * 8, %r12
    movq PROCESS + 4 * 8, %r11
    movq PROCESS + 5 * 8, %r10
    movq PROCESS + 6 * 8, %r9
    movq PROCESS + 7 * 8, %r8
    movq PROCESS + 8 * 8, %rbp
    movq PROCESS + 9 * 8, %rdi
    movq PROCESS + 10 * 8, %rsi
    movq PROCESS + 11 * 8, %rdx
    movq PROCESS + 12 * 8, %rcx
    movq PROCESS + 13 * 8, %rbx
    movq PROCESS + 14 * 8, %rax
    movl $PROCESS + 17 * 8, %esp
    iretq

# The trap's entry has pushed all but these registers already.
leave:
    movq %r15, PROCESS + 0 * 8
    movq %r14, PROCESS + 1 * 8
    movq %r13, PROCESS + 2 * 8
    movq %r12, PROCESS + 3 * 8
    movq %r11, PROCESS + 4 * 8
    movq %r10, PROCESS + 5 * 8
    movq %r9, PROCESS + 6 * 8
    movq %r8, PROCESS + 7 * 8
    movq %rbp, PROCESS + 8 * 8
    movq %rdi, PROCESS + 9 * 8
    movq %rsi, PROCESS + 10 * 8
    movq %rdx, PROCESS + 11 * 8
    movq %rcx, PROCESS + 12 * 8
    movq %rbx, PROCESS + 13 * 8
    clts
    fxsave64 VECTOR_STATE
    xchgq %rax, PROCESS + 14 * 8        # This one waits for the others, and from here on nothing is stored.

    movl $CONTROL + EXTENDED, %eax
    movq %rax, %cr4
    fninit
    ldmxcsr default_mxcsr(%rip)
    movl $default_flags, %esp
    popfq
    movl $16, %eax                      # The process may have loaded others.
    movl %eax, %ds
    movl %eax, %es
    movl %eax, %ss
    movl %eax, %fs                      # On some processors, 0 alone leaves the old base.
    movl %eax, %gs
    movl $0, %eax
    movl %eax, %fs
    movl %eax, %gs
    movq KERNEL, %rcx
    movq KERNEL + 8, %rsp
    movq KERNEL + 16, %rbx
    movq KERNEL + 24, %rbp
    movq KERNEL + 32, %r12
    movq KERNEL + 40, %r13
    movq KERNEL + 48, %r14
    movq KERNEL + 56, %r15
    jmp *%rcx

# The process gets its own x87 and SSE registers. What the kernel left in the upper halves of the AVX registers and in cr2
# is erased, so that there is nothing of the kernel's for a process to find.
#
# A process with x87 and SSE has no AVX, whose registers aren't saved. One without them has all three switched off by TS.
.org ENTERS
enters:
    vzeroall
    movl $0, %eax
    movq %rax, %cr2
    fninit                              # Some processors would leave the last addresses that the x87 used.
    fxrstor64 VECTOR_STATE
    movl $CONTROL + EXTENDED, %eax
    movl $PROTECTION + SWITCHED, %edx
    movl $CONTROL, %esi
    movl $PROTECTION, %edi
    cmpl $0, HAS_VECTORS
    cmovneq %rsi, %rax
    cmovneq %rdi, %rdx
    jmp cleared

# Says that the timer's last interrupt has been dealt with. Until then, there are no more of them. The timer runs on
# all the time, so if it has interrupted since, the process that starts now loses its turn.
.org ENTER
enter:
    movq %rcx, %rsi
    movl $0x80b, %ecx                   # EOI
    movl $0, %eax
    movl $0, %edx
    wrmsr
    movq %rsi, %rcx
    jmp enters

# A core that another one wakes comes here, once `launch` has sent it through its trampoline.
.org START
.code32
.org START + 0xc0
start_other:
    movl $16, %eax
    movl %eax, %ds
    movl %eax, %es
    movl %eax, %ss
    movl %eax, %fs
    movl %eax, %gs
    movl $24, %eax                      # AMD's INIT may leave a 16-bit task, and long mode takes none.
    ltr %ax
    jmp begin

.org START + 0xe0
start_gdt:
    .quad 0
    .quad 0x00cf9b000000ffff            # Ring 0 code, 32-bit
    .quad 0x00cf93000000ffff            # Ring 0 data
    .quad 0x0000890000000065 + ((task - header) << 16) + ((BASE >> 16 & 0xff) << 32) + (BASE >> 24 << 56)
.code64

# Memory in pages of 2 MiB, all for ring 0, but for the windows of the other cores. `run` puts the process's pages behind
# that, for ring 3. Nothing else is mapped, so the processor can't even read ahead from the window of another core. Every
# entry is marked as accessed, and as dirty where it maps a page, so the processor never writes to these tables.
.org TABLES
pml4:
    .quad pdpt + 0x27
    .fill 511, 8, 0
pdpt:
    .quad pd + 0x27
    .fill 511, 8, 0
pd:
.set i, 0
.rept KERNEL_END / PAGE
    .if i >= 4 * CORES || i % 4 != 3 || PAGE * i == WINDOW
    .quad PAGE * i + 0xe3
    .else
    .quad 0
    .endif
    .set i, i + 1
.endr
space:                                  # The process's pages
    .fill 512 - KERNEL_END / PAGE, 8, 0

# The kernel's code comes to a door by a jump, with the place to go on at in rcx. Each core goes on in its own copy of
# this stub, which it knows by where its tables are. The kernel's code is compiled, and it is proved to keep to memory
# of its own. The windows and these copies aren't.

# Runs a process until it traps. The kernel has its registers at rdi, and its pages at rsi, rdx, r10, r8 and r9. Those are 0
# where it has none. The registers are copied, so that a trap has a fixed place to push them to. The pages are not.
#
# The process needs each page to be aligned, and all of this to be apart. If it weren't, this core would stop for good. The
# rest of that is at `check`, which comes first.
.org RUN
run:
    movq %rsi, %rax
    orq %rdx, %rax
    orq %r10, %rax
    orq %r8, %rax
    orq %r9, %rax
    testl $PAGE - 1, %eax
    jne park                            # The processor can't map such a page.
    movq %rcx, OWN + BASE
    movq %rbx, OWN + BASE + 8
    movq %rdi, %rbx
    .set i, 0
    .irp page, %rsi, %rdx, %r10, %r8, %r9
    leaq 0xe7(\page), %rax              # A page of 2 MiB: present, for ring 3, writable, accessed and dirty
    testq \page, \page
    cmoveq \page, %rax
    movq %rax, space + 8 * i
    .set i, i + 1
    .endr
    movl $0, %edi
1:  movl %edi, %edx
    addq %rbx, %rdx
    movzbl (%rdx), %esi
    movl %edi, %edx
    addl $WINDOW, %edx
    movb %sil, (%rdx)
    addl $1, %edi
    cmpl $IMAGE, %edi
    jne 1b
    andl $0xffff, VECTOR_STATE + 24     # `fxrstor` would trap on other bits of MXCSR.
    movl THREAD, %eax                   # Below 4 GiB, so it is an address that `wrmsr` takes.
    movl $0, %edx
    movl $0xc0000100, %ecx
    wrmsr
    movl $BASE + BACK, %ecx
    xchgq %rdi, OWN + BASE + 72         # This waits for the stores.
    jmp enter

.org BACK
back:
    movl $0, %edi
1:  movl %edi, %edx
    addl $WINDOW, %edx
    movzbl (%rdx), %esi
    movl %edi, %edx
    addq %rbx, %rdx
    movb %sil, (%rdx)
    addl $1, %edi
    cmpl $IMAGE, %edi
    jne 1b
    movq OWN + BASE + 8, %rbx
    movq OWN + BASE, %rcx
    xchgq %rcx, OWN + BASE              # This waits for the stores.
    jmp away

# Leaves the lowest address of a new stack in rax, all of it zeros, or -11 if there is none. Its size is to be rsi. Only
# the first core has stacks to give, one for each other core.
.org RESERVE
reserve:
    cmpq $STACK_SIZE, %rsi
    ja 2f
    movl OWN + BASE + 16, %eax
    cmpl $CORES, %eax
    je 2f
    addl $1, OWN + BASE + 16
    shll $23, %eax
    addl $STACKS, %eax
    movl %eax, %edx
    addl $STACK_SIZE, %eax
    movl $0, %esi
1:  movb %sil, (%rdx)
    addl $1, %edx
    cmpl %eax, %edx
    jne 1b
    subl $STACK_SIZE, %eax
    xchgq %rsi, OWN + BASE              # This waits for the stores.
    jmp away
2:  xchgq %rax, OWN + BASE
    movq $-11, %rax
    jmp away

# A thread that ends gives its stack back, and nobody gets that again.
.org RELEASE
release:
    xchgq %rax, OWN + BASE              # This waits for the stores.
    movl $0, %eax
    jmp away

# All of these go back to the kernel here.
.org AWAY
away:
    jmp *%rcx

# Its core has nothing left to do. Once its stores are in memory, it goes round for ever.
.org PARK
park:
    xchgq %rax, OWN + BASE
round:
    pause
    jmp round

# A core that has been woken starts its thread, with the registers that `launch` noted for it.
.org ADOPT
adopt:
    movq OWN + BASE + 32, %rcx
    movq OWN + BASE + 40, %rdx
    movq OWN + BASE + 48, %r8
    movq OWN + BASE + 56, %r9
    movq OWN + BASE + 64, %rsi
    xchgq %rax, OWN + BASE              # This waits for the stores.
    movl $0, %eax
    jmp away

# Starts a thread on the next core that has a stack. It goes on at rcx as well, with 0 in rax, and the same rdx,
# rsi, r8 and r9. Here, rax has the core's number, or -11 if there is none.
#
# A processor wakes up in real mode, in the page below 1 MiB that the second message names. So this puts 28 bytes of code
# there. Each swap is for its lock, which leaves nothing in the processor's store buffer.
.org LAUNCH
launch:
    movl OWN + BASE + 24, %eax
    cmpl OWN + BASE + 16, %eax
    je 9f
    addl $1, OWN + BASE + 24
    movq %rcx, %r10
    .set core, 1
    .rept CORES - 1
    .set THERE, 0x800000 * core + 0x100000
    .set TRAMPOLINE, TRAMPOLINES + 0x1000 * (core - 1)
    cmpl $core, %eax
    jne 1f
    movq %rcx, THERE + OWN + 32
    movq %rdx, THERE + OWN + 40
    movq %r8, THERE + OWN + 48
    movq %r9, THERE + OWN + 56
    movq %rsi, THERE + OWN + 64
    .macro put offset, value
    movl $\value, %eax
    xchgl %eax, TRAMPOLINE + \offset
    .endm
    put 0x00, 0x16010f66                # lgdtl 0x1a of this page
    put 0x04, 0xb866001a + TRAMPOLINE    # movl $0x11, %eax: PE and ET
    put 0x08, 0x11
    put 0x0c, 0x0fc48966                # movl %eax, %esp, whose upper half INIT may leave as anything
    put 0x10, 0xea66c022                # movl %eax, %cr0
    put 0x14, THERE + START + 0xc0      # ljmpl $8, $start_other
    put 0x18, 0x1f0008                  # What `lgdtl` loads: four descriptors,
    put 0x1c, THERE + START + 0xe0      # and where they are
    .purgem put
    movl $0x830, %ecx                   # A message
    movl $core, %edx                    # to that processor
    movl $0x4500, %eax                  # INIT
    wrmsr
    movl $0x4600 + TRAMPOLINE / 0x1000, %eax # Start there.
    wrmsr
    movl $core, %eax
    movq %r10, %rcx
    jmp away
1:  .set core, core + 1
    .endr
9:  xchgq %rax, OWN + BASE
    movq $-11, %rax
    jmp away

# What `run` does first. Here, rax has a bit for each 2 MiB that are in use, by their number. The registers may be in two of
# these. Nothing that a kernel has is in the first, so the lowest bit stands for no page, and any number of these may go.
.org CHECK
check:
    movl $0, %eax
    movq %rdi, %r11
    shrq $21, %r11
    btsq %r11, %rax
    leaq IMAGE - 1(%rdi), %r11
    shrq $21, %r11
    btsq %r11, %rax
    .irp page, %rsi, %rdx, %r10, %r8, %r9
    andq $-2, %rax
    movq \page, %r11
    shrq $21, %r11
    btsq %r11, %rax
    jc park
    .endr
    jmp run

.org DOORS
.irp gate, CHECK, RESERVE, RELEASE, PARK, LAUNCH
    .balign 16
    movq %cr3, %rax
    addq $\gate - TABLES, %rax
    jmp go_there
.endr
    .balign 16
go_there:
    jmp *%rax

.org OWN
    .quad 0                             # Where to go on, while a gate has no other place for it
    .quad 0                             # The kernel's rbx
    .if REGION == 0
    .quad 1                             # The next core to get a stack
    .quad 1                             # The next one to start
    .else
    .quad CORES                         # Only the first core does that.
    .quad CORES
    .endif
    .fill 5, 8, 0                       # rcx, rdx, r8, r9 and rsi for the thread of this core
    .quad 0                             # Only to swap with

.org PAYLOAD
