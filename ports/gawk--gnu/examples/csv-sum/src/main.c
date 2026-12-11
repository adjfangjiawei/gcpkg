#include <stdio.h>
#include <stdlib.h>

int main(void) {
    FILE *p = popen("printf 'a,10\nb,20\nc,12\n' | gawk -F, '{s+=$2} END{print s}'", "r");
    if (!p) return 1;
    int sum = 0;
    int n = fscanf(p, "%d", &sum);
    pclose(p);
    if (n != 1 || sum != 42) return 2;
    printf("gawk CSV sum OK: %d\n", sum);
    return 0;
}
