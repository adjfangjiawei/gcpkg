#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("printf '0.1\n0.5\n0.9\n' | gsl-histogram 0 1 2 >/dev/null") != 0) return 1;
    if (system("gsl-randist 42 5 gaussian 1.0 >/dev/null") != 0) return 2;
    printf("gsl-cli histogram + randist OK\n");
    return 0;
}
