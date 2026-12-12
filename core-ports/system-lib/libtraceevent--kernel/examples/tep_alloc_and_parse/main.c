#include <traceevent/event-parse.h>
#include <stdio.h>

int main(void) {
    struct tep_handle *tep = tep_alloc();
    if (!tep) return 1;
    tep_set_cpus(tep, 4);
    tep_set_long_size(tep, 8);
    int cpus = tep_get_cpus(tep);
    printf("libtraceevent cpus=%d long_size=%d\n", cpus, tep_get_long_size(tep));
    tep_free(tep);
    return cpus == 4 ? 0 : 2;
}
