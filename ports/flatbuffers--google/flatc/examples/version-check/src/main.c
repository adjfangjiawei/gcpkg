#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("flatc --version") != 0) return 1;
    printf("flatc --version OK\n");
    return 0;
}
