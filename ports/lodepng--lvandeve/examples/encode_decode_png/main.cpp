#include <lodepng.h>
#include <lodepng.cpp>
#include <cstdio>
#include <vector>

int main() {
    std::vector<unsigned char> img(4 * 4 * 4, 200), png, dec;
    unsigned w = 0, h = 0;
    if (lodepng::encode(png, img, 4, 4) != 0) return 1;
    if (lodepng::decode(dec, w, h, png) != 0) return 2;
    std::printf("lodepng png_bytes=%zu decoded=%ux%u\n", png.size(), w, h);
    return (w == 4 && h == 4 && dec == img) ? 0 : 3;
}
