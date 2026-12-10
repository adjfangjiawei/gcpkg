#include <stdio.h>
#include <stdlib.h>

int main(void) {
    FILE *p = popen("gawk 'BEGIN{printf "%d\n", int(sqrt(144) + 2^3)}'", "r");
    if (!p) return 1;
    int v = 0;
    int n = fscanf(p, "%d", &v);
    pclose(p);
    if (n != 1 || v != 20) return 2;
    printf("gawk math builtins OK: %d\n", v);
    return 0;
}
