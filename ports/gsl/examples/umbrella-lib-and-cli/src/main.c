#include <gsl/gsl_sf_gamma.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    double g = gsl_sf_gamma(5.0);
    if (fabs(g - 24.0) > 1e-9) return 1;
    if (system("command -v gsl-histogram >/dev/null") != 0) return 2;
    printf("gsl umbrella OK: gamma(5)=%.1f + gsl-histogram ready\n", g);
    return 0;
}
