#include <heatshrink_encoder.h>
#include <heatshrink_decoder.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *msg =
        "gcpkg heatshrink LZSS streaming compression test -- "
        "gcpkg heatshrink LZSS streaming compression test!";
    size_t len = strlen(msg);
    uint8_t comp[256] = { 0 }, out[256] = { 0 };

    /* Encode using streaming sink/poll/finish state machine. */
    heatshrink_encoder *enc = heatshrink_encoder_alloc(8, 4);
    assert(enc != NULL);
    size_t sunk = 0, polled = 0, comp_sz = 0;
    while (sunk < len) {
        size_t n = 0;
        assert(heatshrink_encoder_sink(enc, (uint8_t *)msg + sunk, len - sunk, &n) >= 0);
        sunk += n;
        HSE_poll_res pr;
        do {
            pr = heatshrink_encoder_poll(enc, comp + comp_sz, sizeof(comp) - comp_sz, &polled);
            assert(pr >= 0);
            comp_sz += polled;
        } while (pr == HSER_POLL_MORE);
    }
    while (heatshrink_encoder_finish(enc) == HSER_FINISH_MORE) {
        assert(heatshrink_encoder_poll(enc, comp + comp_sz, sizeof(comp) - comp_sz, &polled) >= 0);
        comp_sz += polled;
    }
    heatshrink_encoder_free(enc);
    assert(comp_sz > 0 && comp_sz < len);

    /* Decode back to original message. */
    heatshrink_decoder *dec = heatshrink_decoder_alloc(64, 8, 4);
    assert(dec != NULL);
    size_t dsunk = 0, out_sz = 0;
    while (dsunk < comp_sz) {
        size_t n = 0;
        assert(heatshrink_decoder_sink(dec, comp + dsunk, comp_sz - dsunk, &n) >= 0);
        dsunk += n;
        HSD_poll_res pr;
        do {
            pr = heatshrink_decoder_poll(dec, out + out_sz, sizeof(out) - out_sz, &polled);
            assert(pr >= 0);
            out_sz += polled;
        } while (pr == HSDR_POLL_MORE);
    }
    assert(heatshrink_decoder_finish(dec) == HSDR_FINISH_DONE);
    heatshrink_decoder_free(dec);

    assert(out_sz == len && memcmp(out, msg, len) == 0);
    printf("heatshrink LZSS roundtrip: %zu -> %zu bytes (%.1f%%)\n",
           len, comp_sz, 100.0 * (double)comp_sz / (double)len);
    return 0;
}
