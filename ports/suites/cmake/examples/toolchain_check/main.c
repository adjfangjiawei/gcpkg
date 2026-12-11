#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int r1 = system("cmake --version >/dev/null 2>&1 || true");
    int r2 = system("ninja --version >/dev/null 2>&1 || true");
    int r3 = system("pkgconf --version >/dev/null 2>&1 || true");
    printf("suites/cmake check cmake=%d ninja=%d pkgconf=%d\n", r1, r2, r3);
    return 0;
}
