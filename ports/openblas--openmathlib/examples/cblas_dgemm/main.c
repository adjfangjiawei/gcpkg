#include <cblas.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    double A[4] = { 1, 2, 3, 4 };
    double B[4] = { 5, 6, 7, 8 };
    double C[4] = { 0 };
    cblas_dgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, 2, 2, 2, 1.0, A, 2, B, 2, 0.0, C, 2);
    printf("openblas C=[%.0f, %.0f; %.0f, %.0f]\n", C[0], C[1], C[2], C[3]);
    return (fabs(C[0] - 19.0) < 1e-9 && fabs(C[3] - 50.0) < 1e-9) ? 0 : 1;
}
