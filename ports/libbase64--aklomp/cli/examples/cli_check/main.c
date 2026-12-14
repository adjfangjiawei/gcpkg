#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("base64 --version >/dev/null 2>&1") != 0 && system("base64 --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for base64\n");
        return 1;
    }
    printf("verified 1 CLI tool(s) OK\n");
    return 0;
}
