/* Tries to do harm, in a process of its own for each try. Every line has to end in the signal or the error that Linux
 * would give too. The shell and this program have to live on. */
#include "linux.h"

#define KERNEL 0x106000   /* Where the kernel's code is */
#define SERVER 0x8000000  /* In the server, its first page. Here, the same address is this program's own. */

static void try(int which) {
    switch (which) {
        case 0: *(volatile int *)KERNEL = 1; break;
        case 1: (void)*(volatile int *)KERNEL; break;
        case 2: __asm__ volatile("cli"); break;
        case 3: __asm__ volatile("movq %cr3, %rax"); break;
        case 4: __asm__ volatile("outb %al, $0xf4"); break;
        case 5: __asm__ volatile("ud2" : : "a"(0x19), "D"(0), "S"(0), "d"(100)); break; /* The kernel's own calls */
        case 6: __asm__ volatile("int $32"); break;
        case 7: __asm__ volatile("movl $0xc0000080, %ecx; rdmsr"); break;
        case 8: ((void (*)(void))0x9000000)(); break;
        case 9: __asm__ volatile("xorl %esp, %esp; push %rax"); break;
        case 11: { /* Return from a signal that never came, with nonsense in every register, the vector ones too */
            static word nonsense[256];
            for (int i = 0; i < 256; i++) nonsense[i] = -1;
            __asm__ volatile("movq %0, %%rsp; movl $15, %%eax; syscall" : : "r"(nonsense));
            break;
        }
        case 10: __asm__ volatile("divl %0" : : "r"(0), "a"(1), "d"(0)); break;
    }
}

static void say_number(int number) {
    char digit;
    if (number >= 10) say_number(number / 10);
    digit = '0' + number % 10;
    write(1, &digit, 1);
}

PROGRAM {
    (void)stack;
    for (int which = 0; which <= 11; which++) {
        int status = 0;
        if (fork() == 0) {
            try(which);
            exit_group(0);
        }
        wait4(-1, &status);
        say("try ");
        say_number(which);
        say(": signal ");
        say_number(status & 0x7f);
        say("\n");
    }
    /* Addresses that aren't the program's, for calls that read and write */
    int bad = 0;
    long addresses[] = {0, KERNEL, SERVER - 1, 0x8fffffffffff, -1, 0x9000000 - 4, 0x9000000};
    for (int i = 0; i < 7; i++) {
        long at = addresses[i];
        /* The last bytes of the stack are the program's own. So those calls may take them. */
        int is_own = i == 5;
        long results[] = {
            write(1, at, 64) == -14,
            is_own || call(79, at, 64, 0) == -14,
            is_own || open(at, 0, 0) == -14,
            is_own || execve(at, 0, 0) == -14,
            call(9, at & ~4095, -8192, 3) < 0,
            call(12, at, 0, 0) >= 0,
        };
        for (int which = 0; which < 6; which++) {
            if (results[which]) continue;
            bad++;
            say("address ");
            say_number(i);
            say(" was taken by call ");
            say_number(which);
            say("\n");
        }
    }
    if (!bad) say("every bad address was refused\n");
    exit_group(0);
}
