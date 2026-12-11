#include <keyutils.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("keyctl --version >/dev/null") != 0) return 1;
    printf("keyutils umbrella OK: lib=%s + keyctl ready\n", keyutils_version_string);
    return 0;
}
