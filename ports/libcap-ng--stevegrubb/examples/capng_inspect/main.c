#include <cap-ng.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    capng_clear(CAPNG_SELECT_BOTH);
    capng_update(CAPNG_ADD, CAPNG_EFFECTIVE | CAPNG_PERMITTED, CAP_NET_RAW);
    int has = capng_have_capability(CAPNG_EFFECTIVE, CAP_NET_RAW);
    const char *name = capng_capability_to_name(CAP_NET_RAW);
    printf("cap=%s has=%d\n", name ? name : "?", has);
    return (has == 1 && name && strcmp(name, "net_raw") == 0) ? 0 : 1;
}
