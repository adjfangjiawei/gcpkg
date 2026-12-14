#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("scmp_sys_resolver --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("scmp_sys_resolver --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for scmp_sys_resolver: rc=%d\n", rc);
        return 1;
    }
    printf("scmp_sys_resolver CLI verification OK\n");
    return 0;
}
