#include <assert.h>
#include <brotli/decode.h>
#include <brotli/encode.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *src = "gcpkg modular brotli compression test -- repeated text repeated text repeated text!";
    size_t slen = strlen(src);
    uint8_t comp[512], decomp[512];
    size_t clen = sizeof(comp), dlen = sizeof(decomp);
    assert(BrotliEncoderCompress(6, BROTLI_DEFAULT_WINDOW, BROTLI_MODE_TEXT, slen, (const uint8_t *)src, &clen, comp));
    assert(BrotliDecoderDecompress(clen, comp, &dlen, decomp) == BROTLI_DECODER_RESULT_SUCCESS);
    assert(dlen == slen && memcmp(src, decomp, slen) == 0);
    printf("Brotli umbrella roundtrip %zu -> %zu -> %zu bytes\n", slen, clen, dlen);
    return 0;
}
