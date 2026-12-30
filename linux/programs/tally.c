/* Counts the lines and bytes that it reads, like `wc`. */
#include "linux.h"

static void say_number(word number) {
    char text[24];
    int at = 24;
    do text[--at] = '0' + number % 10;
    while (number /= 10);
    write(1, text + at, 24 - at);
}

PROGRAM {
    (void)stack;
    static char piece[512];
    word lines = 0, bytes = 0;
    long size;
    while ((size = read(0, piece, sizeof piece)) > 0) {
        bytes += size;
        for (long i = 0; i < size; i++) lines += piece[i] == '\n';
    }
    say_number(lines);
    say(" lines, ");
    say_number(bytes);
    say(" bytes\n");
    exit_group(0);
}
