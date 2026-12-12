#include <webp/encode.h>
#include <webp/mux.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

int main(void) {
    uint8_t rgba[8 * 8 * 4];
    memset(rgba, 200, sizeof(rgba));
    uint8_t *buf = NULL;
    size_t sz = WebPEncodeLosslessRGBA(rgba, 8, 8, 8 * 4, &buf);
    if (!sz || !buf) return 1;

    WebPData img = { buf, sz };
    WebPMux *mux = WebPMuxCreate(&img, 1);
    WebPFree(buf);
    if (!mux) return 2;

    const uint8_t exif_bytes[] = { 'G', 'C', 'P', 'K', 'G' };
    WebPData exif = { exif_bytes, sizeof(exif_bytes) };
    if (WebPMuxSetChunk(mux, "EXIF", &exif, 1) != WEBP_MUX_OK) { WebPMuxDelete(mux); return 3; }

    WebPData assembled;
    WebPDataInit(&assembled);
    WebPMuxError err = WebPMuxAssemble(mux, &assembled);
    WebPMuxDelete(mux);
    if (err != WEBP_MUX_OK || assembled.size == 0) { WebPDataClear(&assembled); return 4; }
    printf("libwebpmux OK assembled_bytes=%zu\n", assembled.size);
    WebPDataClear(&assembled);
    return 0;
}
