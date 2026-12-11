#include <gsl/gsl_sf_bessel.h>
#include <gsl/gsl_statistics_double.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    double j0 = gsl_sf_bessel_J0(5.0);
    double data[5] = {2.0, 4.0, 4.0, 4.0, 6.0};
    double mean = gsl_stats_mean(data, 1, 5);
    if (fabs(mean - 4.0) > 1e-12 || fabs(j0 - (-0.177596771314)) > 1e-6) return 1;
    printf("libgsl OK: J0(5)=%.6f mean=%.2f\n", j0, mean);
    return 0;
}
