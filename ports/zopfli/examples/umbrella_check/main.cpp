#include <zopfli.h>
#include <zopflipng_lib.h>
#include <cstdio>
#include <cstdlib>

int main() {
    ZopfliOptions opt;
    ZopfliInitOptions(&opt);
    opt.numiterations = 5;
    const unsigned char src[] = "gcpkg zopfli umbrella";
    unsigned char *out = nullptr;
    size_t outsize = 0;
    ZopfliCompress(&opt, ZOPFLI_FORMAT_ZLIB, src, sizeof(src), &out, &outsize);
    ZopfliPNGOptions png_opt;
    std::printf("zopfli umbrella zlib_out=%zu png_iters=%d\n", outsize, png_opt.num_iterations);
    std::free(out);
    return (outsize > 0 && png_opt.use_zopfli) ? 0 : 1;
}
