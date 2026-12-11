#include <gsl/gsl_linalg.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    double a_data[] = { 2.0, 1.0, 1.0, 3.0 };
    double b_data[] = { 5.0, 10.0 };
    gsl_matrix_view m = gsl_matrix_view_array(a_data, 2, 2);
    gsl_vector_view b = gsl_vector_view_array(b_data, 2);
    gsl_vector *x = gsl_vector_alloc(2);
    gsl_permutation *p = gsl_permutation_alloc(2);
    int s = 0;
    gsl_linalg_LU_decomp(&m.matrix, p, &s);
    gsl_linalg_LU_solve(&m.matrix, p, &b.vector, x);
    double x0 = gsl_vector_get(x, 0), x1 = gsl_vector_get(x, 1);
    gsl_permutation_free(p);
    gsl_vector_free(x);
    if (fabs(x0 - 1.0) > 1e-9 || fabs(x1 - 3.0) > 1e-9) return 1;
    printf("libgsl LU solve OK: x=(%.2f, %.2f)\n", x0, x1);
    return 0;
}
