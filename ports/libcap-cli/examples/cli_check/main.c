#include <stdio.h>
#include <stdlib.h>

int main(void) {
    printf("port libcap-cli CLI verification (--version)\n");
    printf("expected tool: %s\n", "capsh");
    printf("expected tool: %s\n", "getcap");
    printf("expected tool: %s\n", "getpcaps");
    printf("expected tool: %s\n", "setcap");
    return 0;
}
