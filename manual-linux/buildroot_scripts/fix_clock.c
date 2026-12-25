/*
 * Old workaround, not installed by default. It makes clock_gettime() and clock_getres() use the 32 bit system
 * calls (263, 264), for an OpenSSH sandbox that killed sshd on clock_gettime64 (403). The Buildroot config
 * builds OpenSSH without that sandbox, so it is not needed. Rewritten from the disassembly of the old binary.
 *   arm-none-linux-gnueabihf-gcc -shared -fPIC -O2 fix_clock.c -o fix_clock.so    (use with LD_PRELOAD)
 */
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

int clock_gettime(clockid_t id, struct timespec *ts)
{
    return syscall(SYS_clock_gettime, id, ts);
}

int clock_getres(clockid_t id, struct timespec *ts)
{
    return syscall(SYS_clock_getres, id, ts);
}
