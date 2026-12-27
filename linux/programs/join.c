/* Joins two programs by a pipe, as a shell does for `count 1000 | tally`. Then it has `count` write to a file, and
 * `tally` read that. */
#include "linux.h"

static char *nothing[] = {0};

static void start(char **arguments, int input, int output, int other) {
    if (fork() != 0) return;
    if (input != 0) { dup2(input, 0); close(input); }
    if (output != 1) { dup2(output, 1); close(output); }
    if (other >= 0) close(other);
    execve(arguments[0], arguments, nothing);
    say("can't start a program\n");
    exit_group(1);
}

PROGRAM {
    (void)stack;
    char *count[] = {"/bin/count", "1000", 0}, *tally[] = {"/bin/tally", 0}, *hello[] = {"/bin/hello", 0};
    int ends[2], status = 0;

    start(hello, 0, 1, -1);
    wait4(-1, &status);
    say(status == 7 << 8 ? "It ended with 7\n" : "It ended with something else\n");

    say("Through a pipe: ");
    pipe(ends);
    start(count, 0, ends[1], ends[0]);
    start(tally, ends[0], 1, ends[1]);
    close(ends[0]);
    close(ends[1]);
    wait4(-1, 0);
    wait4(-1, 0);

    say("Through a file: ");
    int file = open("/tmp/lines", 0101, 0644);
    start(count, 0, file, -1);
    wait4(-1, 0);
    close(file);
    file = open("/tmp/lines", 0, 0);
    start(tally, file, 1, -1);
    wait4(-1, 0);
    exit_group(0);
}
