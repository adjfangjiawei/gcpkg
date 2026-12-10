#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("go version") != 0) return 1;
    printf("golang toolchain OK\n");
    return 0;
}
