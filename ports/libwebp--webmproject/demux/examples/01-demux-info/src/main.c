#include <webp/demux.h>
#include <webp/encode.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

int main(void) {
    uint8_t rgba[8 * 8 * 4];
    memset(rgba, 96, sizeof(rgba));
    uint8_t *buf = NULL;
    size_t sz = WebPEncodeLosslessRGBA(rgba, 8, 8, 8 * 4, &buf);
    if (!sz || !buf) return 1;

    WebPData data = { buf, sz };
    WebPDemuxer *demux = WebPDemux(&data);
    if (!demux) { WebPFree(buf); return 2; }
    uint32_t w = WebPDemuxGetI(demux, WEBP_FF_CANVAS_WIDTH);
    uint32_t h = WebPDemuxGetI(demux, WEBP_FF_CANVAS_HEIGHT);
    uint32_t frames = WebPDemuxGetI(demux, WEBP_FF_FRAME_COUNT);
    WebPDemuxDelete(demux);
    WebPFree(buf);
    printf("libwebpdemux OK canvas=%ux%u frames=%u\n", w, h, frames);
    return (w == 8 && h == 8 && frames == 1) ? 0 : 3;
}
