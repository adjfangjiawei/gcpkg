#include <webp/sharpyuv/sharpyuv.h>
#include <webp/decode.h>
#include <webp/encode.h>
#include <webp/demux.h>
#include <webp/mux.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

int main(void) {
    uint8_t rgba[8 * 8 * 4];
    memset(rgba, 180, sizeof(rgba));
    uint8_t *buf = NULL;
    size_t sz = WebPEncodeLosslessRGBA(rgba, 8, 8, 8 * 4, &buf);
    if (!sz || !buf) return 1;

    WebPData img = { buf, sz };
    WebPMux *mux = WebPMuxCreate(&img, 1);
    WebPFree(buf);
    if (!mux) return 2;

    const uint8_t tag[] = { 'O', 'K' };
    WebPData exif = { tag, sizeof(tag) };
    if (WebPMuxSetChunk(mux, "EXIF", &exif, 1) != WEBP_MUX_OK) return 3;

    WebPData out;
    WebPDataInit(&out);
    if (WebPMuxAssemble(mux, &out) != WEBP_MUX_OK) return 4;
    WebPMuxDelete(mux);

    WebPDemuxer *demux = WebPDemux(&out);
    if (!demux) { WebPDataClear(&out); return 5; }
    uint32_t flags = WebPDemuxGetI(demux, WEBP_FF_FORMAT_FLAGS);
    WebPDemuxDelete(demux);
    WebPDataClear(&out);

    printf("libwebp umbrella OK sharpyuv=0x%x enc=0x%x has_exif=%d\n",
           SharpYuvGetVersion(), WebPGetEncoderVersion(), (flags & EXIF_FLAG) ? 1 : 0);
    return (flags & EXIF_FLAG) ? 0 : 6;
}
