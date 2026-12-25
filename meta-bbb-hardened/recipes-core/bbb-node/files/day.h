/* The last 24 hours, one entry per minute: was the broker reachable, which nodes reported. No I/O, so it can be tested on the PC. */
#ifndef DAY_H
#define DAY_H
#include <stdint.h>
#include <string.h>

#define DAY_MIN 1440
enum { HUB, LIVING, BATH, NODES };
#define F_NET 1u                    /* broker reachable */
#define F_KNOWN(n) (2u << (2 * (n)))  /* the node could be judged in this minute */
#define F_UP(n) (4u << (2 * (n)))     /* ... and it was online */

struct minute { uint32_t t; uint16_t flags, blocked; };  /* t: minutes since 1970, 0 = never written */
struct day { struct minute m[DAY_MIN]; };

static inline void day_put(struct day *d, uint32_t t, unsigned flags, unsigned blocked)
{
    struct minute *m = &d->m[t % DAY_MIN];
    m->t = t;
    m->flags = (uint16_t)flags;
    m->blocked = (uint16_t)(blocked > 65535 ? 65535 : blocked);
}

struct day_sum { int minutes, out, known[NODES], up[NODES]; unsigned blocked; };

/* entries older than 24 h or from the future (clock was wrong) do not count */
static inline struct day_sum day_sum(const struct day *d, uint32_t now)
{
    struct day_sum s;
    memset(&s, 0, sizeof(s));
    for (int i = 0; i < DAY_MIN; i++) {
        const struct minute *m = &d->m[i];
        if (!m->t || m->t > now || now - m->t >= DAY_MIN)
            continue;
        s.minutes++;
        s.blocked += m->blocked;
        if (!(m->flags & F_NET))
            s.out++;
        for (int n = 0; n < NODES; n++) {
            s.known[n] += !!(m->flags & F_KNOWN(n));
            s.up[n] += (m->flags & F_KNOWN(n)) && (m->flags & F_UP(n));
        }
    }
    return s;
}

/* the last hour of answer times; the median, because single values of a public broker jump between 20 ms and 2 s */
struct times { int v[60], n, at; };
static inline void times_add(struct times *t, int ms)
{
    t->v[t->at] = ms;
    t->at = (t->at + 1) % 60;
    t->n += t->n < 60;
}
static inline int times_median(const struct times *t)
{
    int s[60];
    if (!t->n)
        return -1;
    for (int i = 0; i < t->n; i++) {  /* insertion sort */
        int j = i;
        for (; j && s[j - 1] > t->v[i]; j--)
            s[j] = s[j - 1];
        s[j] = t->v[i];
    }
    return s[t->n / 2];
}

/* When did a node last report, and what does that say now? limit: longest normal gap in seconds. */
struct seen { int64_t last, since; };  /* last report; since when we are listening (0 = not connected) */
static inline unsigned node_flags(const struct seen *s, int n, int64_t now, int limit)
{
    if (!s->since)
        return 0;
    if (s->last >= s->since && now - s->last <= limit)
        return F_KNOWN(n) | F_UP(n);
    /* right after connecting, silence means nothing yet */
    return now - s->since > limit ? F_KNOWN(n) : 0;
}

/* value of "key":<number> in a JSON text, or def; good enough for the few fixed fields of our own nodes */
static inline long json_int(const char *json, const char *key, long def)
{
    char k[40];
    size_t l = strlen(key);
    if (l + 4 > sizeof(k))
        return def;
    k[0] = '"';
    memcpy(k + 1, key, l);
    memcpy(k + 1 + l, "\":", 3);
    const char *p = strstr(json, k);
    if (!p)
        return def;
    p += l + 3;
    while (*p == ' ')
        p++;
    int neg = *p == '-';
    p += neg;
    if (*p < '0' || *p > '9')
        return def;
    long v = 0;
    for (int i = 0; i < 9 && *p >= '0' && *p <= '9'; i++)
        v = v * 10 + (*p++ - '0');
    return neg ? -v : v;
}
#endif
