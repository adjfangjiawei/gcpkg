#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("linkicc --version >/dev/null 2>&1") != 0 && system("linkicc --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for linkicc\n");
        return 1;
    }
    if (system("psicc --version >/dev/null 2>&1") != 0 && system("psicc --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for psicc\n");
        return 1;
    }
    if (system("transicc --version >/dev/null 2>&1") != 0 && system("transicc --help >/dev/null 2>&1") != 0) {
        fprintf(stderr, "CLI check failed for transicc\n");
        return 1;
    }
    printf("verified 3 CLI tool(s) OK\n");
    return 0;
}
