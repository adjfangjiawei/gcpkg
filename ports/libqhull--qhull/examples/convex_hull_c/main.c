#include <libqhull_r/qhull_ra.h>
#include <stdio.h>

int main(void) {
    coordT pts[12] = {
        0.0, 0.0, 0.0,
        1.0, 0.0, 0.0,
        0.0, 1.0, 0.0,
        0.0, 0.0, 1.0
    };
    qhT qh_qh;
    qhT *qh = &qh_qh;
    QHULL_LIB_CHECK
    qh_zero(qh, stderr);
    int err = qh_new_qhull(qh, 3, 4, pts, False, (char*)"qhull FA", NULL, stderr);
    if (err) return 1;
    double vol = qh->totvol;
    int facets = qh->num_facets;
    qh_freeqhull(qh, !qh_ALL);
    int curlong, totlong;
    qh_memfreeshort(qh, &curlong, &totlong);
    printf("libqhull facets=%d vol=%.6f ok\n", facets, vol);
    return (facets == 4 && vol > 0.16 && vol < 0.17) ? 0 : 2;
}
