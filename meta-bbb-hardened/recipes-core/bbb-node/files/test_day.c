/* host test: cc -Wall -Werror -o t test_day.c && ./t */
#include <stdio.h>
#include "day.h"
static int bad, n;
#define T(x) do { n++; if (!(x)) { bad++; printf("FAIL line %d: %s\n", __LINE__, #x); } } while (0)
int main(void)
{
    static struct day d;
    uint32_t now = 29970000;
    struct day_sum s = day_sum(&d, now);
    T(s.minutes == 0 && s.out == 0);
    for (uint32_t t = now - 2000; t <= now; t++)
        day_put(&d, t, F_NET | F_KNOWN(HUB) | F_UP(HUB) | F_KNOWN(BATH) | (t % 10 ? F_UP(BATH) : 0), 1);
    s = day_sum(&d, now);
    T(s.minutes == 1440 && s.out == 0 && s.blocked == 1440);
    T(s.known[HUB] == 1440 && s.up[HUB] == 1440 && s.known[LIVING] == 0);
    T(s.known[BATH] == 1440 && s.up[BATH] == 1296);
    s = day_sum(&d, now + 60);                          /* one hour later without records */
    T(s.minutes == 1380);
    day_put(&d, now + 1, 0, 70000);                     /* outage, counter limited */
    s = day_sum(&d, now + 1);
    T(s.out == 1 && s.known[HUB] == 1439 && s.blocked == 1439 + 65535);
    day_put(&d, now + 5000, F_NET, 0);                  /* clock was in the future */
    T(day_sum(&d, now + 1).minutes == 1439);
    struct seen e = { 0, 0 };
    T(node_flags(&e, HUB, 1000, 150) == 0);             /* not connected: unknown */
    e.since = 1000;
    T(node_flags(&e, HUB, 1100, 150) == 0);             /* just connected: unknown */
    T(node_flags(&e, HUB, 1151, 150) == F_KNOWN(HUB));  /* silent for too long: offline */
    e.last = 1160;
    T(node_flags(&e, BATH, 1200, 150) == (F_KNOWN(BATH) | F_UP(BATH)));
    e.since = 1300;                                     /* reconnected, the old report does not count */
    T(node_flags(&e, HUB, 1305, 150) == 0);
    T(json_int("{\"a\":1,\"period_s\":300}", "period_s", 7) == 300);
    T(json_int("{\"period_s\": -5}", "period_s", 7) == -5);
    T(json_int("{\"period_s\":\"x\"}", "period_s", 7) == 7);
    T(json_int("{}", "period_s", 7) == 7);
    T(json_int("{\"period_s\":99999999999999999999}", "period_s", 7) == 999999999);
    static struct times a;
    T(times_median(&a) == -1);
    times_add(&a, 500);
    T(times_median(&a) == 500);
    times_add(&a, 20);
    times_add(&a, 90);
    T(times_median(&a) == 90);
    for (int i = 0; i < 60; i++)
        times_add(&a, 1000 - i);
    T(a.n == 60 && times_median(&a) == 971);
    printf("%d checks, %d failed\n", n, bad);
    return bad;
}
