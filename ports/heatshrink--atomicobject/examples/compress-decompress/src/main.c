#include <heatshrink_encoder.h>
#include <heatshrink_decoder.h>
#include <heatshrink_encoder.c>
#include <heatshrink_decoder.c>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *msg = "gcpkg heatshrink LZSS compression test gcpkg heatshrink LZSS!";
    size_t len = strlen(msg);
    uint8_t comp[256] = {0}, out[256] = {0};

    heatshrink_encoder enc;
    heatshrink_encoder_reset(&enc);
    size_t sunk = 0, polled = 0, comp_sz = 0;
    while (sunk < len) {
        size_t n = 0;
        heatshrink_encoder_sink(&enc, (uint8_t *)msg + sunk, len - sunk, &n);
        sunk += n;
        while (heatshrink_encoder_poll(&enc, comp + comp_sz, sizeof(comp) - comp_sz, &polled) == HSER_POLL_MORE)
            comp_sz += polled;
        comp_sz += polled;
    }
    while (heatshrink_encoder_finish(&enc) == HSER_FINISH_MORE) {
        heatshrink_encoder_poll(&enc, comp + comp_sz, sizeof(comp) - comp_sz, &polled);
        comp_sz += polled;
    }

    heatshrink_decoder dec;
    heatshrink_decoder_reset(&dec);
    size_t dsunk = 0, out_sz = 0;
    while (dsunk < comp_sz) {
        size_t n = 0;
        heatshrink_decoder_sink(&dec, comp + dsunk, comp_sz - dsunk, &n);
        dsunk += n;
        while (heatshrink_decoder_poll(&dec, out + out_sz, sizeof(out) - out_sz, &polled) == HSDR_POLL_MORE)
            out_sz += polled;
        out_sz += polled;
    }
    heatshrink_decoder_finish(&dec);
    if (out_sz != len || memcmp(out, msg, len) != 0) return 1;
    printf("heatshrink LZSS OK: %zu -> %zu bytes\n", len, comp_sz);
    return 0;
}
