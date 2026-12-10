#include <ev.h>
#include <stdio.h>

static int fired = 0;
static void on_timer(EV_P_ ev_timer *w, int revents) {
    (void)revents;
    ++fired;
    ev_timer_stop(EV_A_ w);
}

int main(void) {
    struct ev_loop *loop = ev_loop_new(EVFLAG_AUTO);
    if (!loop) return 1;
    ev_timer t;
    ev_timer_init(&t, on_timer, 0.005, 0.0);
    ev_timer_start(loop, &t);
    ev_run(loop, 0);
    ev_loop_destroy(loop);
    printf("libev %d.%d timer fired=%d\n", ev_version_major(), ev_version_minor(), fired);
    return fired == 1 ? 0 : 2;
}
