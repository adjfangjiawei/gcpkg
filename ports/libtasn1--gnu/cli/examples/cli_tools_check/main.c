#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("asn1Parser --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("asn1Parser --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for asn1Parser: rc=%d\n", rc);
        return 1;
    }
    printf("asn1Parser CLI verification OK\n");
    return 0;
}
