#include <stdio.h>
#include <stdlib.h>

int main(void) {
    FILE *f = fopen("tri.obj", "w");
    if (!f) return 1;
    fprintf(f, "v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n");
    fclose(f);

    if (system("draco_encoder -i tri.obj -o tri.drc >/dev/null 2>&1") != 0) {
        fprintf(stderr, "draco_encoder failed\n");
        return 2;
    }
    if (system("draco_decoder -i tri.drc -o tri_out.obj >/dev/null 2>&1") != 0) {
        fprintf(stderr, "draco_decoder failed\n");
        return 3;
    }
    remove("tri.obj");
    remove("tri.drc");
    remove("tri_out.obj");
    printf("draco-tools CLI encode+decode roundtrip OK\n");
    return 0;
}
