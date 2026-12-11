#include <libavutil/base64.h>
#include <libavutil/md5.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const uint8_t msg[] = "gcpkg";
    uint8_t digest[16];
    av_md5_sum(digest, msg, 5);
    char b64[64];
    av_base64_encode(b64, sizeof(b64), msg, 5);
    if (strcmp(b64, "Z2Nwa2c=") != 0) return 1;
    printf("ffmpeg-avutil MD5+Base64 OK: b64=%s md5[0]=%02x\n", b64, digest[0]);
    return 0;
}
