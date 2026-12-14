#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("mmdblookup --version >/dev/null 2>&1") != 0 && system("mmdblookup --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for mmdblookup\n");
        return 1;
    }
    printf("verified 1 CLI tool(s) OK\n");
    return 0;
}
