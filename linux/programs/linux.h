/* Linux's calls, for programs without a C library. */
typedef unsigned long word;

static inline long call(long number, long a, long b, long c) {
    long result;
    register long fourth __asm__("r10") = 0; /* `wait4` has one more than we use. */
    __asm__ volatile("syscall" : "=a"(result) : "a"(number), "D"(a), "S"(b), "d"(c), "r"(fourth) : "rcx", "r11", "memory");
    return result;
}

static inline word length(const char *text) {
    word it = 0;
    while (text[it]) it++;
    return it;
}

#define read(file, to, size) call(0, file, (long)(to), size)
#define write(file, from, size) call(1, file, (long)(from), size)
#define open(path, flags, mode) call(2, (long)(path), flags, mode)
#define close(file) call(3, file, 0, 0)
#define pipe(files) call(22, (long)(files), 0, 0)
#define dup2(from, to) call(33, from, to, 0)
#define fork() call(57, 0, 0, 0)
#define execve(path, arguments, environment) call(59, (long)(path), (long)(arguments), (long)(environment))
#define wait4(pid, status) call(61, pid, (long)(status), 0)
#define say(text) write(1, text, length(text))

__attribute__((noreturn)) static inline void exit_group(int status) {
    for (;;) call(231, status, 0, 0);
}

/* The stack is as Linux leaves it, and `run` gets it. */
#define PROGRAM \
    __asm__(".globl _start\n_start: xorl %ebp, %ebp\nmovq %rsp, %rdi\nandq $-16, %rsp\ncall run\n"); \
    __attribute__((noreturn, used)) void run(word *stack)
