#include <blend2d/blend2d.h>
#include <cstdio>

int main() {
    BLImage img(64, 64, BL_FORMAT_PRGB32);
    BLContext ctx(img);
    ctx.fillAll(BLRgba32(0xFF112233u));
    ctx.end();
    BLImageData data{};
    if (img.getData(&data) != BL_SUCCESS) return 1;
    std::printf("blend2d %dx%d stride=%lld\n", data.size.w, data.size.h, (long long)data.stride);
    return (data.size.w == 64 && data.size.h == 64) ? 0 : 2;
}
