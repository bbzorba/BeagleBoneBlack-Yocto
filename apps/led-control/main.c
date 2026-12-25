/* Set the trigger or the brightness of user LED 3. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "bbb_led.h"

#define USR_LED_NUMBER 3

static const char *const triggers[] = {"none",       "timer", "heartbeat", "mmc0",      "mmc1",
                                       "default-on", "gpio",  "pwm",       "transient", "oneshot"};

static void usage(const char *name)
{
    printf("Usage: %s <control_option> <value>\n", name);
    printf("valid control options: brightness, trigger\n");
    printf("value for brightness: 0 or 1\n");
    printf("value for trigger: none, timer, heartbeat, mmc0, mmc1, default-on, gpio, pwm, transient, or oneshot\n");
}

static int valid_trigger(const char *value)
{
    size_t i;

    for (i = 0; i < sizeof(triggers) / sizeof(triggers[0]); i++)
        if (strcmp(value, triggers[i]) == 0)
            return 1;
    return 0;
}

int main(int argc, char *argv[])
{
    if (argc != 3) {
        usage(argv[0]);
        return EXIT_FAILURE;
    }
    if (strcmp(argv[1], "trigger") == 0) {
        if (!valid_trigger(argv[2])) {
            printf("Invalid trigger value.\n");
            usage(argv[0]);
            return EXIT_FAILURE;
        }
        return led_write(USR_LED_NUMBER, "trigger", argv[2]) ? EXIT_FAILURE : EXIT_SUCCESS;
    }
    if (strcmp(argv[1], "brightness") == 0) {
        if (strcmp(argv[2], "0") != 0 && strcmp(argv[2], "1") != 0) {
            printf("Invalid brightness value. Valid values are: 0 or 1\n");
            return EXIT_FAILURE;
        }
        return led_write(USR_LED_NUMBER, "brightness", argv[2]) ? EXIT_FAILURE : EXIT_SUCCESS;
    }
    printf("Invalid control option. Valid options are: brightness, trigger\n");
    return EXIT_FAILURE;
}
