#include <cvcuda/Version.h>
#include <stdio.h>

int main(void) {
    uint32_t ver = cvcudaGetVersion();
    printf("cv-cuda version=%u (header=%u)\n", (unsigned)ver, (unsigned)CVCUDA_VERSION);
    return (ver > 0) ? 0 : 1;
}
