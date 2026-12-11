#include <stdio.h>
#include <libswresample/swresample.h>

int main(void) {
    unsigned ver = swresample_version();
    SwrContext *swr = swr_alloc();
    if (!swr) {
        fprintf(stderr, "swr_alloc failed\n");
        return 1;
    }
    swr_free(&swr);
    printf("libswresample version=%u.%u.%u\n",
           (ver >> 16) & 0xff, (ver >> 8) & 0xff, ver & 0xff);
    return 0;
}
