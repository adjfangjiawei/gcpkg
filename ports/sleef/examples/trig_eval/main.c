#include <sleef.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    double s = Sleef_sin_u10(1.0);
    double c = Sleef_cos_u10(1.0);
    double norm = s * s + c * c;
    printf("sleef sin(1)=%.6f cos(1)=%.6f norm=%.6f\n", s, c, norm);
    return fabs(norm - 1.0) < 1e-6 ? 0 : 1;
}
