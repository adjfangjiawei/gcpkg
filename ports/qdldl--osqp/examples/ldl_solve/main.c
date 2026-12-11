#include <qdldl/qdldl.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    /* 2x2 SPD matrix A = [[4, 1], [1, 3]], upper triangle CSC */
    QDLDL_int n = 2;
    QDLDL_int Ap[3] = { 0, 1, 3 };
    QDLDL_int Ai[3] = { 0, 0, 1 };
    QDLDL_float Ax[3] = { 4.0, 1.0, 3.0 };
    QDLDL_int etree[2], Lnz[2], iwork[6];
    QDLDL_bool bwork[2];
    QDLDL_int sumLnz = QDLDL_etree(n, Ap, Ai, iwork, Lnz, etree);
    if (sumLnz < 0) return 1;
    QDLDL_int Lp[3], Li[2];
    QDLDL_float Lx[2], D[2], Dinv[2], fwork[2];
    QDLDL_int pos = QDLDL_factor(n, Ap, Ai, Ax, Lp, Li, Lx, D, Dinv, Lnz, etree, bwork, iwork, fwork);
    if (pos != 2) return 2;
    QDLDL_float x[2] = { 5.0, 4.0 }; /* A * [1, 1]^T = [5, 4]^T */
    QDLDL_solve(n, Lp, Li, Lx, Dinv, x);
    printf("qdldl x=[%.4f, %.4f] ok\n", (double)x[0], (double)x[1]);
    return (fabs(x[0] - 1.0) < 1e-6 && fabs(x[1] - 1.0) < 1e-6) ? 0 : 3;
}
