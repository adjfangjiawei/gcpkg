#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("grpcurl --version >/dev/null 2>&1 || true");
    printf("grpcurl cli check rc=%d\n", rc);
    return 0;
}
