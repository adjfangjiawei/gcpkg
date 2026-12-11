#include <nlopt.h>
#include <math.h>
#include <stdio.h>

static double obj(unsigned n, const double *x, double *grad, void *data) {
    (void)n; (void)grad; (void)data;
    double d = x[0] - 3.0;
    return d * d + 1.0;
}

int main(void) {
    nlopt_opt opt = nlopt_create(NLOPT_LN_NELDERMEAD, 1);
    nlopt_set_min_objective(opt, obj, NULL);
    nlopt_set_xtol_rel(opt, 1e-6);
    double x[1] = { 0.0 }, minf = 0.0;
    nlopt_result r = nlopt_optimize(opt, x, &minf);
    int maj, min, bug;
    nlopt_version(&maj, &min, &bug);
    printf("nlopt %d.%d.%d rc=%d x=%.4f f=%.4f\n", maj, min, bug, (int)r, x[0], minf);
    nlopt_destroy(opt);
    return (r > 0 && fabs(x[0] - 3.0) < 1e-3 && fabs(minf - 1.0) < 1e-3) ? 0 : 1;
}
