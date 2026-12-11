#include <libusockets.h>
#include <stdio.h>

static void on_wakeup(struct us_loop_t* l) { (void)l; }
static void on_pre(struct us_loop_t* l) { (void)l; }
static void on_post(struct us_loop_t* l) { (void)l; }

int main(void) {
    struct us_loop_t* loop = us_create_loop(NULL, on_wakeup, on_pre, on_post, 0);
    if (!loop) return 1;
    printf("usockets loop=%p\n", (void*)loop);
    us_loop_free(loop);
    return 0;
}
