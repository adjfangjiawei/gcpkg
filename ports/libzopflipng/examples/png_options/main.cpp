#include <zopflipng_lib.h>
#include <cstdio>

int main() {
    ZopfliPNGOptions opt;
    std::printf("libzopflipng iterations=%d use_zopfli=%d\n",
                opt.num_iterations, opt.use_zopfli ? 1 : 0);
    return opt.use_zopfli ? 0 : 1;
}
