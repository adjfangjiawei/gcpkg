#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("hdparm -V") != 0) return 1;
    printf("hdparm CLI OK\n");
    return 0;
}
