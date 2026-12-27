/* The smallest program that shows anything. */
#include "linux.h"

PROGRAM {
    (void)stack;
    say("Hello from a Linux program\n");
    exit_group(7);
}
