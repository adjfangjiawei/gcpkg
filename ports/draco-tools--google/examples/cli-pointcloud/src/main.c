#include <stdio.h>
#include <stdlib.h>

int main(void) {
    FILE *f = fopen("pts.ply", "w");
    if (!f) return 1;
    fprintf(f, "ply\nformat ascii 1.0\nelement vertex 3\n"
               "property float x\nproperty float y\nproperty float z\nend_header\n"
               "0 0 0\n1 0 0\n0 1 0\n");
    fclose(f);
    int rc = system("draco_encoder -point_cloud -i pts.ply -o pts.drc >/dev/null 2>&1");
    remove("pts.ply");
    remove("pts.drc");
    if (rc != 0) return 2;
    printf("draco-tools point-cloud CLI OK\n");
    return 0;
}
