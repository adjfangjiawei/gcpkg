#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("make --version | head -n 1") != 0) return 1;
    printf("gmake CLI OK\n");
    return 0;
}
