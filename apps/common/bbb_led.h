/* User LEDs through /sys/class/leds. LED_BASE in the environment replaces that folder (for tests). */
#ifndef BBB_LED_H
#define BBB_LED_H

#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* Open one file of user LED 0..3 for writing. Older kernels name the LEDs usr0..usr3,
 * mainline kernels call usr0 "heartbeat" and usr1 "mmc0". */
static inline int led_open(unsigned int led, const char *file)
{
    static const char *const mainline[] = {"heartbeat", "mmc0", "usr2", "usr3"};
    const char *base = getenv("LED_BASE");
    char path[512];

    if (led > 3)
        return -1;
    if (base == NULL || base[0] == '\0')
        base = "/sys/class/leds";
    snprintf(path, sizeof(path), "%s/beaglebone:green:usr%u/%s", base, led, file);
    if (access(path, F_OK) != 0)
        snprintf(path, sizeof(path), "%s/beaglebone:green:%s/%s", base, mainline[led], file);
    return open(path, O_WRONLY | O_TRUNC);
}

/* Write the text to the LED file. Returns 0, or -1 with a message. */
static inline int led_write(unsigned int led, const char *file, const char *text)
{
    int fd = led_open(led, file);
    size_t len = strlen(text);
    int ret = 0;

    if (fd < 0) {
        perror("Failed to open LED file");
        return -1;
    }
    if (write(fd, text, len) != (ssize_t)len) {
        perror("Failed to write LED file");
        ret = -1;
    }
    close(fd);
    return ret;
}

#endif
