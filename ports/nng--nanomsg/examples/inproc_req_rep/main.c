#include <nng/nng.h>
#include <nng/protocol/pair0/pair.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    nng_socket a, b;
    if (nng_pair0_open(&a) != 0 || nng_pair0_open(&b) != 0) return 1;
    if (nng_listen(a, "inproc://gcpkg_nng_ex", NULL, 0) != 0) return 2;
    if (nng_dial(b, "inproc://gcpkg_nng_ex", NULL, 0) != 0) return 3;
    nng_send(b, "hi", 3, 0);
    char buf[16] = {0};
    size_t sz = sizeof(buf);
    nng_recv(a, buf, &sz, 0);
    printf("nng %s recv=%s\n", nng_version(), buf);
    nng_close(b);
    nng_close(a);
    return strcmp(buf, "hi") == 0 ? 0 : 4;
}
