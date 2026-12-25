/*
 * Study room node: one MQTT/TLS connection to the broker.
 *   - publishes the state of this board once a minute (retained) and online/offline as last will
 *   - listens to the other nodes and keeps their availability and the broker outages of the last 24 h
 * The broker is public: no names, addresses or keys in the messages, and everything received is untrusted.
 * Runs as its own user without any rights; what needs root (firewall counter, update history) comes from files.
 */
#include <errno.h>
#include <fcntl.h>
#include <mosquitto.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/random.h>
#include <sys/socket.h>
#include <sys/statvfs.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>
#include "day.h"

#define ROOT "bbzorba/home-hub/v1"
#define PERIOD 60
#define HUB_LIMIT 150              /* the hub reports every 60 s */
#define SAVE_EVERY 15              /* minutes; spares the SD card */
#define DAY_FILE "/data/node/day.bin"

static const char *host = "broker.hivemq.com";
static const char *me = ROOT "/study_room";
static char t_state[80], t_status[80];
static volatile sig_atomic_t stop;
static int connected, living_online, bath_limit = 660, state_mid = -1;
static int64_t sent_ms;
static struct seen seen[NODES];
static struct day day;
static struct times answer;

static int64_t mono_ms(void)
{
    struct timespec t;
    clock_gettime(CLOCK_BOOTTIME, &t);
    return t.tv_sec * 1000LL + t.tv_nsec / 1000000;
}
static int64_t mono(void) { return mono_ms() / 1000; }

static void say(const char *f, ...)
{
    va_list a;
    va_start(a, f);
    vprintf(f, a);
    va_end(a);
    putchar('\n');
    fflush(stdout);
}

/* tells systemd that we are alive; without this for WatchdogSec the service is restarted */
static void notify(const char *text)
{
    const char *path = getenv("NOTIFY_SOCKET");
    struct sockaddr_un a = { .sun_family = AF_UNIX };
    size_t l = path ? strlen(path) : 0;
    if (!l || l >= sizeof(a.sun_path))
        return;
    memcpy(a.sun_path, path, l);
    if (a.sun_path[0] == '@')
        a.sun_path[0] = 0;
    int s = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0);
    if (s < 0)
        return;
    sendto(s, text, strlen(text), 0, (struct sockaddr *)&a, (socklen_t)(offsetof(struct sockaddr_un, sun_path) + l));
    close(s);
}

/* first number in a file, or def */
static long file_num(const char *path, long def)
{
    long v = def;
    FILE *f = fopen(path, "re");
    if (f) {
        if (fscanf(f, "%ld", &v) != 1)
            v = def;
        fclose(f);
    }
    return v;
}

static double cpu_pct(void)
{
    static unsigned long long t0, i0;
    unsigned long long v[8] = { 0 }, t = 0, idle;
    FILE *f = fopen("/proc/stat", "re");
    if (!f)
        return 0;
    int n = fscanf(f, "cpu %llu %llu %llu %llu %llu %llu %llu %llu", v, v + 1, v + 2, v + 3, v + 4, v + 5, v + 6, v + 7);
    fclose(f);
    if (n < 5)
        return 0;
    for (int i = 0; i < 8; i++)
        t += v[i];
    idle = v[3] + v[4];
    double p = t > t0 ? 100.0 * (double)((t - t0) - (idle - i0)) / (double)(t - t0) : 0;
    t0 = t;
    i0 = idle;
    return p < 0 ? 0 : p;
}

static double mem_pct(void)
{
    char k[32];
    unsigned long long v, total = 0, avail = 0;
    FILE *f = fopen("/proc/meminfo", "re");
    if (!f)
        return 0;
    while (fscanf(f, "%31s %llu%*[^\n]", k, &v) == 2) {
        if (!strcmp(k, "MemTotal:"))
            total = v;
        if (!strcmp(k, "MemAvailable:"))
            avail = v;
    }
    fclose(f);
    return total ? 100.0 * (double)(total - avail) / (double)total : 0;
}

static int data_pct(void)
{
    struct statvfs s;
    if (statvfs("/data", &s) || !s.f_blocks)
        return 0;
    return (int)((s.f_blocks - s.f_bfree) * 100 / s.f_blocks);
}

/* the clock is wrong until the network time arrived: nothing is recorded before */
static uint32_t minute_now(void) { return access("/run/systemd/timesync/synchronized", F_OK) ? 0 : (uint32_t)(time(NULL) / 60); }

static void day_load(void)
{
    int f = open(DAY_FILE, O_RDONLY | O_CLOEXEC);
    if (f < 0)
        return;
    if (read(f, &day, sizeof(day)) != (ssize_t)sizeof(day))
        memset(&day, 0, sizeof(day));
    close(f);
}

static void day_save(void)
{
    int f = open(DAY_FILE ".new", O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
    if (f < 0)
        return;
    int ok = write(f, &day, sizeof(day)) == (ssize_t)sizeof(day) && !fsync(f);
    close(f);
    if (ok)
        rename(DAY_FILE ".new", DAY_FILE);
}

static void record_minute(void)
{
    static uint32_t last;
    static long blocked0 = -1;
    uint32_t t = minute_now();
    if (!t || t == last)
        return;
    int64_t now = mono();
    long b = file_num("/run/bbb/blocked", -1);
    unsigned flags = 0;
    if (connected) {
        flags = F_NET | node_flags(&seen[HUB], HUB, now, HUB_LIMIT) | node_flags(&seen[BATH], BATH, now, bath_limit);
        /* the plant node has no own connection: the hub says whether it hears it; hub silent = unknown */
        if (flags & F_UP(HUB))
            flags |= F_KNOWN(LIVING) | (living_online ? F_UP(LIVING) : 0);
    }
    day_put(&day, t, flags, b >= 0 && blocked0 >= 0 && b > blocked0 ? (unsigned)(b - blocked0) : 0);
    if (b >= 0)
        blocked0 = b;
    last = t;
    if (t % SAVE_EVERY == 0)
        day_save();
}

static const char *pct(char *b, size_t n, int up, int known)
{
    if (known < 5)
        return "null";
    snprintf(b, n, "%.1f", 100.0 * up / known);
    return b;
}
static const char *num(char *b, size_t n, long v)
{
    if (v < 0)
        return "null";
    snprintf(b, n, "%ld", v);
    return b;
}

static void publish_state(struct mosquitto *m)
{
    static char slot;
    char j[800], a[NODES][16], n[4][24];
    if (!slot) {
        char c[512] = "";
        FILE *f = fopen("/proc/cmdline", "re");
        if (f) {
            if (!fgets(c, sizeof(c), f))
                c[0] = 0;
            fclose(f);
        }
        const char *p = strstr(c, "rauc.slot=");
        slot = p && (p[10] == 'A' || p[10] == 'B') ? p[10] : '?';
    }
    struct day_sum s = day_sum(&day, (uint32_t)(time(NULL) / 60));
    long ok = 0, back = 0;
    FILE *f = fopen("/data/updates/count", "re");
    if (f) {
        if (fscanf(f, "%ld %ld", &ok, &back) != 2)
            ok = back = 0;
        fclose(f);
    }
    int l = snprintf(j, sizeof(j),
        "{\"node\":\"study_room\",\"fw\":\"" FW "\",\"uptime_s\":%lld,\"ts\":%lld,\"period_s\":%d,"
        "\"sys\":{\"slot\":\"%c\",\"cpu_pct\":%.1f,\"mem_pct\":%.1f,\"data_pct\":%d,\"net_mbit\":%s,\"boot_s\":%s},"
        "\"net\":{\"broker_ms\":%s,\"out_min\":%d,\"win_min\":%d},"
        "\"up\":{\"hub\":%s,\"living_room\":%s,\"bathroom\":%s},"
        "\"sec\":{\"blocked\":%u},\"upd\":{\"ok\":%ld,\"back\":%ld}}",
        (long long)mono(), (long long)time(NULL), PERIOD, slot, cpu_pct(), mem_pct(), data_pct(),
        num(n[0], sizeof(n[0]), file_num("/sys/class/net/eth0/speed", -1)), num(n[1], sizeof(n[1]), file_num("/run/bbb/boot_s", -1)),
        num(n[2], sizeof(n[2]), times_median(&answer)), s.out, s.minutes,
        pct(a[HUB], sizeof(a[HUB]), s.up[HUB], s.known[HUB]), pct(a[LIVING], sizeof(a[LIVING]), s.up[LIVING], s.known[LIVING]),
        pct(a[BATH], sizeof(a[BATH]), s.up[BATH], s.known[BATH]), s.blocked, ok, back);
    if (l < 0 || l >= (int)sizeof(j))
        return;
    sent_ms = mono_ms();
    mosquitto_publish(m, &state_mid, t_state, l, j, 1, true);
}

static void on_connect(struct mosquitto *m, void *o, int rc)
{
    (void)o;
    if (rc) {
        say("broker refuses: %s", mosquitto_connack_string(rc));
        return;
    }
    connected = 1;
    living_online = 0;
    for (int i = 0; i < NODES; i++)
        seen[i].since = mono();
    mosquitto_publish(m, NULL, t_status, 6, "online", 1, true);
    mosquitto_subscribe(m, NULL, ROOT "/state", 0);
    mosquitto_subscribe(m, NULL, ROOT "/bathroom/state", 0);
    mosquitto_subscribe(m, NULL, t_status, 1);
    say("connected");
    publish_state(m);
}

static void on_disconnect(struct mosquitto *m, void *o, int rc)
{
    (void)m, (void)o;
    if (connected)
        say("connection lost (%s)", mosquitto_strerror(rc));
    connected = 0;
    for (int i = 0; i < NODES; i++)
        seen[i].since = 0;
}

static void on_publish(struct mosquitto *m, void *o, int mid)
{
    (void)m, (void)o;
    if (mid == state_mid)
        times_add(&answer, (int)(mono_ms() - sent_ms));  /* until the broker's confirmation; sent with the next report */
}

static void on_message(struct mosquitto *m, void *o, const struct mosquitto_message *g)
{
    (void)o;
    static char p[2048];
    if (g->payloadlen <= 0 || g->payloadlen >= (int)sizeof(p))
        return;
    memcpy(p, g->payload, (size_t)g->payloadlen);
    p[g->payloadlen] = 0;
    if (!strcmp(g->topic, t_status)) {
        /* the end of an old connection was reported late, or somebody else wrote it */
        if (strcmp(p, "online"))
            mosquitto_publish(m, NULL, t_status, 6, "online", 1, true);
        return;
    }
    if (g->retain)  /* an old message says nothing about now */
        return;
    if (!strcmp(g->topic, ROOT "/state")) {
        seen[HUB].last = mono();
        const char *l = strstr(p, "\"living_room\":{");
        living_online = l && !strncmp(l + 15, "\"online\":true", 13);
    } else {
        long s = json_int(p, "period_s", 300);
        seen[BATH].last = mono();
        bath_limit = (int)(s < 20 || s > 3600 ? 300 : s) * 2 + 60;
    }
}

static void on_signal(int s) { (void)s; stop = 1; }

int main(void)
{
    unsigned char r[8];
    char id[24], model[64] = "";
    struct sigaction sa = { .sa_handler = on_signal };
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    signal(SIGPIPE, SIG_IGN);

    FILE *f = fopen("/proc/device-tree/model", "re");
    if (f) {
        if (!fgets(model, sizeof(model), f))
            model[0] = 0;
        fclose(f);
    }
    if (!strstr(model, "BeagleBone"))
        me = ROOT "/emu_test";  /* the emulator must not speak for the real node */
    snprintf(t_state, sizeof(t_state), "%s/state", me);
    snprintf(t_status, sizeof(t_status), "%s/status", me);
    if (getrandom(r, sizeof(r), 0) != sizeof(r))
        return 1;
    /* the same id for the life of this process: after a network failure the broker replaces the old connection at once */
    snprintf(id, sizeof(id), "bbb%02x%02x%02x%02x%02x%02x%02x%02x", r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7]);

    mosquitto_lib_init();
    struct mosquitto *m = mosquitto_new(id, true, NULL);
    if (!m || mosquitto_tls_set(m, NULL, "/etc/ssl/certs", NULL, NULL, NULL) || mosquitto_tls_opts_set(m, 1, "tlsv1.2", NULL) ||
        mosquitto_will_set(m, t_status, 7, "offline", 1, true)) {
        say("cannot set up MQTT");
        return 1;
    }
    mosquitto_connect_callback_set(m, on_connect);
    mosquitto_disconnect_callback_set(m, on_disconnect);
    mosquitto_publish_callback_set(m, on_publish);
    mosquitto_message_callback_set(m, on_message);
    day_load();
    cpu_pct();
    notify("READY=1");

    int wait = 5;
    int64_t retry = 0, next = 0, deadline = 0;
    enum { IDLE, OPEN } link = IDLE;
    while (!stop) {
        int64_t now = mono();
        notify("WATCHDOG=1");
        record_minute();
        if (link == IDLE) {
            if (now < retry) {
                usleep(500000);
                continue;
            }
            int e = mosquitto_connect(m, host, 8883, 30);
            now = mono();
            if (e) {
                say("no connection (%s), again in %d s", mosquitto_strerror(e), wait);
                retry = now + wait;
                wait = wait * 2 > 300 ? 300 : wait * 2;
                continue;
            }
            link = OPEN;
            deadline = now + 20;
            next = now + PERIOD;
        }
        int e = mosquitto_loop(m, 500, 1);
        now = mono();
        if (!e && !connected && now > deadline)
            e = MOSQ_ERR_CONN_LOST;  /* TCP is there but the broker never answered */
        if (e) {
            say("link closed (%s), again in %d s", mosquitto_strerror(e), wait);
            mosquitto_disconnect(m);
            on_disconnect(m, NULL, e);
            link = IDLE;
            retry = now + wait;
            wait = wait * 2 > 300 ? 300 : wait * 2;
            continue;
        }
        if (connected) {
            wait = 5;
            if (now >= next) {
                publish_state(m);
                next = now + PERIOD;
            }
        }
    }
    notify("STOPPING=1");
    if (connected) {
        mosquitto_unsubscribe(m, NULL, t_status);
        mosquitto_publish(m, NULL, t_status, 7, "offline", 1, true);
        for (int i = 0; i < 10; i++)
            mosquitto_loop(m, 100, 1);
        mosquitto_disconnect(m);
    }
    day_save();
    mosquitto_destroy(m);
    mosquitto_lib_cleanup();
    return 0;
}
