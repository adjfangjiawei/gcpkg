#include <brotli/encode.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *msg = "gcpkg brotli encoder verification payload";
    uint8_t out[256];
    size_t out_size = sizeof(out);
    BROTLI_BOOL ok = BrotliEncoderCompress(
        BROTLI_DEFAULT_QUALITY, BROTLI_DEFAULT_WINDOW, BROTLI_MODE_TEXT,
        strlen(msg), (const uint8_t *)msg, &out_size, out);
    printf("brotli-enc ver=0x%x ok=%d bytes=%zu\n", BrotliEncoderVersion(), (int)ok, out_size);
    return (ok && out_size > 0) ? 0 : 1;
}
