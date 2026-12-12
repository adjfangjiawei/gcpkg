#include <event2/event.h>
#include <event2/thread.h>
#include <stdio.h>

int main(void) {
    if (evthread_use_pthreads() != 0) {
        fprintf(stderr, "evthread_use_pthreads failed\n");
        return 1;
    }
    struct event_base *base = event_base_new();
    if (!base) return 2;
    printf("libevent_pthreads OK method=%s\n", event_base_get_method(base));
    event_base_free(base);
    return 0;
}
