#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("printf 'alpha\nbeta\ngamma\n' | gperf -t >/dev/null");
    if (rc != 0) return 1;
    printf("gperf perfect hash generation OK\n");
    return 0;
}
