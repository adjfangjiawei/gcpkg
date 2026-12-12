#include <cassert>
#include <cstdint>
#include <iostream>
#include <vector>

#include "libyuv.h"

int main() {
    const int w = 16, h = 16;
    std::vector<uint8_t> y(w * h, 235);       // white luma
    std::vector<uint8_t> u((w / 2) * (h / 2), 128);
    std::vector<uint8_t> v((w / 2) * (h / 2), 128);
    std::vector<uint8_t> argb(w * h * 4, 0);

    int rc = libyuv::I420ToARGB(
        y.data(), w,
        u.data(), w / 2,
        v.data(), w / 2,
        argb.data(), w * 4,
        w, h);
    assert(rc == 0);
    // White in ARGB (BGRA byte order on little-endian) should have high R/G/B and A=255
    assert(argb[0] >= 245 && argb[1] >= 245 && argb[2] >= 245 && argb[3] == 255);

    std::cout << "libyuv OK ver=" << LIBYUV_VERSION
              << " px=(" << int(argb[2]) << "," << int(argb[1]) << "," << int(argb[0]) << "," << int(argb[3]) << ")\n";
    return 0;
}
