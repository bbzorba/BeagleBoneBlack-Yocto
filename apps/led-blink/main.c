/* User LED 0 on for 2 seconds, then off. */
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#include "bbb_led.h"

int main(void)
{
    if (led_write(0, "brightness", "1") != 0)
        return EXIT_FAILURE;
    printf("LED turned ON\n");
    fflush(stdout);

    sleep(2);

    if (led_write(0, "brightness", "0") != 0)
        return EXIT_FAILURE;
    printf("LED turned OFF\n");
    return EXIT_SUCCESS;
}
