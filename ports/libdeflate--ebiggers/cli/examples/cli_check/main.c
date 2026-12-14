#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("libdeflate-gzip --version >/dev/null 2>&1") != 0 && system("libdeflate-gzip --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for libdeflate-gzip\n");
        return 1;
    }
    if (system("libdeflate-gunzip --version >/dev/null 2>&1") != 0 && system("libdeflate-gunzip --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for libdeflate-gunzip\n");
        return 1;
    }
    printf("verified 2 CLI tool(s) OK\n");
    return 0;
}
