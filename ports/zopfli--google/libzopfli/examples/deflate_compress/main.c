#include <zopfli.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    const unsigned char src[] = "gcpkg libzopfli pure-C compression check";
    ZopfliOptions opt;
    ZopfliInitOptions(&opt);
    opt.numiterations = 5;
    unsigned char *out = NULL;
    size_t outsize = 0;
    ZopfliCompress(&opt, ZOPFLI_FORMAT_GZIP, src, sizeof(src), &out, &outsize);
    printf("libzopfli in=%zu out=%zu\n", sizeof(src), outsize);
    free(out);
    return outsize > 0 ? 0 : 1;
}
