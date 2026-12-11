#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("file --version >/dev/null") != 0) return 1;
    printf("file-cli --version OK\n");
    return 0;
}
