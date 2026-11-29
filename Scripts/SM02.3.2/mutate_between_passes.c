/* Qualification-only process interposition. Never linked into an engine target.
   Mutate one byte before the second read-only open, or after at least one
   bounded second-pass chunk has been consumed, of one owned disposable fixture.
   The reader itself and its original caller are unchanged. */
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
static _Atomic int second_fd = -1;
static _Atomic size_t consumed;
static _Atomic int mutated;

static int needs_mode(int flags) {
#if defined(O_TMPFILE)
    return (flags & O_CREAT) || ((flags & O_TMPFILE)==O_TMPFILE);
#else
    return (flags & O_CREAT)!=0;
#endif
}

static int same_path(const char *a, const char *b) {
    if (!a || !b) return 0;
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
    return needs_mode(flags) ? open(path, flags, mode) : open(path, flags);
#else
    static _Atomic(void *) next_open;
    void *symbol=atomic_load(&next_open);
    if (!symbol) { symbol=dlsym(RTLD_NEXT, "open"); if (!symbol) _exit(193); atomic_store(&next_open,symbol); }
    int (*function)(const char *, int, ...)=symbol;
    return needs_mode(flags) ? function(path, flags, mode) : function(path, flags);
#endif
}

static void mutate(const char *path, const char *record) {
    const char *marker = getenv("SM0232_MUTATION_MARKER");
    const char *offset = getenv("SM0232_MUTATION_OFFSET");
    if (!marker || !offset) _exit(190);
    int fd = original_open(path, O_WRONLY, 0);
    if (fd < 0 || pwrite(fd, "X", 1, (off_t)strtoll(offset, NULL, 10)) != 1 || close(fd) != 0) _exit(191);
    int out = original_open(marker, O_WRONLY | O_CREAT | O_EXCL, 0600);
    size_t length = strlen(record);
    if (out < 0 || write(out, record, length) != (ssize_t)length || close(out) != 0) _exit(192);
}

static int intercepted_open(const char *path, int flags, mode_t mode) {
    const char *target = getenv("SM0232_MUTATION_TARGET");
    if (target && same_path(target, path) && (flags & O_ACCMODE) == O_RDONLY) {
        unsigned count = atomic_fetch_add(&opens, 1) + 1;
        if (count == 2) {
            const char *phase=getenv("SM0232_MUTATION_PHASE");
            if (phase && strcmp(phase,"during")==0) {
                int fd=original_open(path,flags,mode); atomic_store(&second_fd,fd); return fd;
            }
            mutate(path,"changed-before-second-open\n");
        }
    }
    return original_open(path, flags, mode);
}

static ssize_t original_read(int fd, void *buffer, size_t count) {
#if defined(__APPLE__)
    return read(fd,buffer,count);
#else
    static _Atomic(void *) next_read;
    void *symbol=atomic_load(&next_read);
    if (!symbol) { symbol=dlsym(RTLD_NEXT,"read"); if (!symbol) _exit(194); atomic_store(&next_read,symbol); }
    ssize_t (*function)(int,void *,size_t)=symbol;
    return function(fd,buffer,count);
#endif
}

static ssize_t intercepted_read(int fd, void *buffer, size_t count) {
    if (fd==atomic_load(&second_fd) && atomic_load(&consumed)>=65536 && !atomic_exchange(&mutated,1))
        mutate(getenv("SM0232_MUTATION_TARGET"),"changed-after-65536-second-pass-bytes\n");
    ssize_t n=original_read(fd,buffer,count);
    if (fd==atomic_load(&second_fd) && n>0) atomic_fetch_add(&consumed,(size_t)n);
    return n;
}

#if defined(__APPLE__)
static int replacement_open(const char *path, int flags, ...) {
    mode_t mode=0;
    if (needs_mode(flags)) { va_list ap; va_start(ap, flags); mode=va_arg(ap, int); va_end(ap); }
    return intercepted_open(path, flags, mode);
}
static ssize_t replacement_read(int fd, void *buffer, size_t count) { return intercepted_read(fd,buffer,count); }
__attribute__((used)) static struct { const void *replacement; const void *replacee; }
interposition[] __attribute__((section("__DATA,__interpose"))) = {{(const void *)replacement_open,(const void *)open},{(const void *)replacement_read,(const void *)read}};
#else
ssize_t read(int fd, void *buffer, size_t count) { return intercepted_read(fd,buffer,count); }
int open(const char *path, int flags, ...) {
    mode_t mode=0;
    if (needs_mode(flags)) { va_list ap; va_start(ap, flags); mode=va_arg(ap, int); va_end(ap); }
    return intercepted_open(path, flags, mode);
}
int open64(const char *path, int flags, ...) {
    mode_t mode=0;
    if (needs_mode(flags)) { va_list ap; va_start(ap, flags); mode=va_arg(ap, int); va_end(ap); }
    return intercepted_open(path, flags, mode);
}
#endif
