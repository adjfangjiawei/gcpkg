#include <lodepng.h>
#include <cassert>
#include <cstdio>
#include <vector>

int main() {
    const unsigned W = 8, H = 8;
    std::vector<unsigned char> img(W * H * 4);
    for (unsigned y = 0; y < H; ++y) {
        for (unsigned x = 0; x < W; ++x) {
            size_t i = (y * W + x) * 4;
            img[i + 0] = static_cast<unsigned char>(x * 32);
            img[i + 1] = static_cast<unsigned char>(y * 32);
            img[i + 2] = 180;
            img[i + 3] = 255;
        }
    }

    std::vector<unsigned char> png;
    unsigned err = lodepng::encode(png, img, W, H);
    assert(err == 0 && png.size() > 32);

    /* Inspect header & decode via lodepng::State. */
    lodepng::State state;
    std::vector<unsigned char> decoded;
    unsigned dw = 0, dh = 0;
    err = lodepng::decode(decoded, dw, dh, state, png);
    assert(err == 0 && dw == W && dh == H);
    assert(state.info_png.color.colortype == LCT_RGBA || state.info_png.color.colortype == LCT_RGB);
    assert(decoded == img);

    std::printf("lodepng 8x8 RGBA: raw=%zu -> png=%zu bytes (lossless roundtrip OK)\n",
                img.size(), png.size());
    return 0;
}
