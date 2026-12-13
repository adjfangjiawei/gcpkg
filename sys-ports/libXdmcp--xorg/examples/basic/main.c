#include <stdio.h>
#include <X11/Xdmcp.h>

int main(void) {
    ARRAY8 arr = {0, NULL};
    int ok = XdmcpAllocARRAY8(&arr, 16);
    printf("libXdmcp alloc=%d len=%u\n", ok, (unsigned)arr.length);
    XdmcpDisposeARRAY8(&arr);
    return ok ? 0 : 1;
}
