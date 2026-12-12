#include <event2/event.h>
#include <event2/buffer.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fired = 0;
static void timer_cb(evutil_socket_t fd, short what, void *arg) {
    (void)fd; (void)what; (void)arg;
    ++fired;
}

int main(void) {
    struct event_base *base = event_base_new();
    if (!base) return 1;
    struct timeval tv = { 0, 5000 };
    struct event *ev = evtimer_new(base, timer_cb, NULL);
    evtimer_add(ev, &tv);
    event_base_dispatch(base);
    event_free(ev);
    event_base_free(base);

    struct evbuffer *buf = evbuffer_new();
    evbuffer_add_printf(buf, "hello %s\n", "libevent");
    size_t n = 0;
    char *line = evbuffer_readln(buf, &n, EVBUFFER_EOL_LF);
    printf("libevent_core %s fired=%d line=%s\n", event_get_version(), fired, line ? line : "?");
    int ok = (fired == 1 && line && strcmp(line, "hello libevent") == 0);
    free(line);
    evbuffer_free(buf);
    return ok ? 0 : 2;
}
