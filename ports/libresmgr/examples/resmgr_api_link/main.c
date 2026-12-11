#include <resmgr.h>
#include <stdio.h>

int main(void) {
    int fd = rsm_open_device("/dev/null", 0);
    printf("libresmgr rsm_open_device returned %d\n", fd);
    return 0;
}
