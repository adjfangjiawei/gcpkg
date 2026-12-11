#include <libyuv.h>
#include <cstdio>
#include <cstring>

int main() {
    unsigned char argb[16 * 16 * 4];
    std::memset(argb, 180, sizeof(argb));
    unsigned char y[16 * 16], u[8 * 8], v[8 * 8];
    int rc = libyuv::ARGBToI420(argb, 16 * 4, y, 16, u, 8, v, 8, 16, 16);
    std::printf("libyuv %d ARGBToI420 rc=%d y0=%u\n", LIBYUV_VERSION, rc, y[0]);
    return rc == 0 ? 0 : 1;
}
