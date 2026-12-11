#include <brotli/decode.h>
#include <stdint.h>
#include <stdio.h>

int main(void) {
    uint32_t ver = BrotliDecoderVersion();
    const uint8_t empty_stream[1] = { 0x06 };
    uint8_t out[16];
    size_t out_size = sizeof(out);
    BrotliDecoderResult r = BrotliDecoderDecompress(sizeof(empty_stream), empty_stream, &out_size, out);
    printf("brotli-dec ver=0x%x res=%d out=%zu\n", ver, (int)r, out_size);
    return (r == BROTLI_DECODER_RESULT_SUCCESS && out_size == 0) ? 0 : 1;
}
