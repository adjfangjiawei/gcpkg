#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("capsh --version >/dev/null 2>&1") != 0 && system("capsh --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for capsh\n");
        return 1;
    }
    if (system("getcap --version >/dev/null 2>&1") != 0 && system("getcap --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for getcap\n");
        return 1;
    }
    if (system("getpcaps --version >/dev/null 2>&1") != 0 && system("getpcaps --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for getpcaps\n");
        return 1;
    }
    if (system("setcap --version >/dev/null 2>&1") != 0 && system("setcap --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for setcap\n");
        return 1;
    }
    printf("verified 4 CLI tool(s) OK\n");
    return 0;
}
