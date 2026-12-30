/* Writes the lines `line 1` up to `line N`, where N is its argument. */
#include "linux.h"

PROGRAM {
    char **arguments = (char **)(stack + 1);
    int count = 0;
    if (stack[0] > 1)
        for (char *it = arguments[1]; *it; it++) count = 10 * count + *it - '0';
    for (int i = 1; i <= count; i++) {
        char line[24] = "line ";
        int size = 5, digits = 1;
        for (int rest = i; rest >= 10; rest /= 10) digits *= 10;
        for (; digits; digits /= 10) line[size++] = '0' + i / digits % 10;
        line[size++] = '\n';
        write(1, line, size);
    }
    exit_group(0);
}
