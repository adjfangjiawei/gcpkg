#include <uv.h>
#include <stdio.h>

static int fired = 0;
static void on_timer(uv_timer_t *h) {
    ++fired;
    uv_close((uv_handle_t *)h, NULL);
}

int main(void) {
    uv_loop_t loop;
    uv_loop_init(&loop);
    uv_timer_t t;
    uv_timer_init(&loop, &t);
    uv_timer_start(&t, on_timer, 5, 0);
    uv_run(&loop, UV_RUN_DEFAULT);
    uv_loop_close(&loop);
    printf("libuv %s fired=%d\n", uv_version_string(), fired);
    return fired == 1 ? 0 : 1;
}
