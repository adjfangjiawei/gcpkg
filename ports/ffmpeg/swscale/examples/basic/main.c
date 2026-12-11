#include <stdio.h>
#include <libswscale/swscale.h>

int main(void) {
    unsigned ver = swscale_version();
    struct SwsContext *sws = sws_getContext(
        64, 64, AV_PIX_FMT_RGB24,
        32, 32, AV_PIX_FMT_YUV420P,
        SWS_BILINEAR, NULL, NULL, NULL);
    if (!sws) {
        fprintf(stderr, "sws_getContext failed\n");
        return 1;
    }
    sws_freeContext(sws);
    printf("libswscale version=%u.%u.%u\n",
           (ver >> 16) & 0xff, (ver >> 8) & 0xff, ver & 0xff);
    return 0;
}
