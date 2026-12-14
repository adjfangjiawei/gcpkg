#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("zopfli -h >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for zopfli: rc=%d\n", rc);
        return 1;
    }
    printf("zopfli CLI verification OK\n");
    return 0;
}
