#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("keyctl --version") != 0) return 1;
    printf("keyutils-cli OK\n");
    return 0;
}
