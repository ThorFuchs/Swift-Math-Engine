/* Qualification-only process interposition. Never linked into an engine target.
   Mutate one byte immediately before the second read-only open of one owned,
   disposable fixture copy. The reader itself and its original caller are unchanged. */
#define _GNU_SOURCE
#include <fcntl.h>
#include <limits.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#if defined(__linux__)
#include <dlfcn.h>
#endif

static _Atomic unsigned opens;

static int same_path(const char *a, const char *b) {
    if (strcmp(a,b)==0) return 1;
    if (strncmp(a,"/private/",9)==0 && strcmp(a+8,b)==0) return 1;
    if (strncmp(b,"/private/",9)==0 && strcmp(a,b+8)==0) return 1;
    const char *base_a=strrchr(a,'/'), *base_b=strrchr(b,'/');
    if (!base_a || !base_b || strcmp(base_a,base_b)!=0) return 0;
    char resolved_a[PATH_MAX], resolved_b[PATH_MAX];
    if (realpath(a,resolved_a) && realpath(b,resolved_b) && strcmp(resolved_a,resolved_b)==0) return 1;
    return 0;
}

static int original_open(const char *path, int flags, mode_t mode) {
#if defined(__APPLE__)
    return (flags & O_CREAT) ? open(path, flags, mode) : open(path, flags);
#else
    static int (*next_open)(const char *, int, ...);
    if (!next_open) next_open = dlsym(RTLD_NEXT, "open");
    return (flags & O_CREAT) ? next_open(path, flags, mode) : next_open(path, flags);
#endif
}

static int intercepted_open(const char *path, int flags, mode_t mode) {
    const char *target = getenv("SM0232_MUTATION_TARGET");
    if (target && same_path(target, path) && (flags & O_ACCMODE) == O_RDONLY) {
        unsigned count = atomic_fetch_add(&opens, 1) + 1;
        if (count == 2) {
            const char *marker = getenv("SM0232_MUTATION_MARKER");
            const char *offset = getenv("SM0232_MUTATION_OFFSET");
            if (!marker || !offset) _exit(190);
            int fd = original_open(path, O_WRONLY, 0);
            if (fd < 0 || pwrite(fd, "X", 1, (off_t)strtoll(offset, NULL, 10)) != 1 || close(fd) != 0) _exit(191);
            int out = original_open(marker, O_WRONLY | O_CREAT | O_EXCL, 0600);
            static const char record[] = "changed-before-second-open\n";
            if (out < 0 || write(out, record, sizeof(record)-1) != sizeof(record)-1 || close(out) != 0) _exit(192);
        }
    }
    return original_open(path, flags, mode);
}

#if defined(__APPLE__)
static int replacement_open(const char *path, int flags, ...) {
    mode_t mode=0;
    if (flags & O_CREAT) { va_list ap; va_start(ap, flags); mode=va_arg(ap, int); va_end(ap); }
    return intercepted_open(path, flags, mode);
}
__attribute__((used)) static struct { const void *replacement; const void *replacee; }
interposition[] __attribute__((section("__DATA,__interpose"))) = {{(const void *)replacement_open,(const void *)open}};
#else
int open(const char *path, int flags, ...) {
    mode_t mode=0;
    if (flags & O_CREAT) { va_list ap; va_start(ap, flags); mode=va_arg(ap, int); va_end(ap); }
    return intercepted_open(path, flags, mode);
}
int open64(const char *path, int flags, ...) {
    mode_t mode=0;
    if (flags & O_CREAT) { va_list ap; va_start(ap, flags); mode=va_arg(ap, int); va_end(ap); }
    return intercepted_open(path, flags, mode);
}
#endif
