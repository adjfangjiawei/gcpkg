#include <dnet.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    struct addr a, b;
    if (addr_aton("192.168.1.10/24", &a) != 0) return 1;
    if (addr_aton("192.168.1.10/24", &b) != 0) return 2;
    char s[64];
    addr_ntop(&a, s, sizeof(s));
    rand_t *r = rand_open();
    uint32_t rv = r ? rand_uint32(r) : 0;
    if (r) rand_close(r);
    printf("addr=%s cmp=%d rand=%u\n", s, addr_cmp(&a, &b), rv);
    return (addr_cmp(&a, &b) == 0 && strcmp(s, "192.168.1.10/24") == 0) ? 0 : 3;
}
