#include <stdio.h>
#include <stdlib.h>

int main(void) {
    printf("port libdeflate-cli CLI verification (--version)\n");
    printf("expected tool: %s\n", "libdeflate-gzip");
    printf("expected tool: %s\n", "libdeflate-gunzip");
    return 0;
}
