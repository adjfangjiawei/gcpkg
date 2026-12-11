#include <ucp/api/ucp.h>
#include <stdio.h>

int main(void) {
    unsigned maj = 0, min = 0, rel = 0;
    ucp_get_version(&maj, &min, &rel);
    printf("ucx ucp version=%u.%u.%u\n", maj, min, rel);
    return maj >= 1 ? 0 : 1;
}
