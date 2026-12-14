#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("attr --version >/dev/null 2>&1") != 0 && system("attr --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for attr\n");
        return 1;
    }
    if (system("getfattr --version >/dev/null 2>&1") != 0 && system("getfattr --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for getfattr\n");
        return 1;
    }
    if (system("setfattr --version >/dev/null 2>&1") != 0 && system("setfattr --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for setfattr\n");
        return 1;
    }
    printf("verified 3 CLI tool(s) OK\n");
    return 0;
}
