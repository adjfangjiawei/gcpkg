#include <lzma.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const uint8_t src[] = "gcpkg xz/liblzma roundtrip compression check";
    uint8_t out[256];
    uint8_t dec[256];
    size_t out_pos = 0, in_pos = 0, dec_pos = 0;
    uint64_t memlimit = UINT64_MAX;
    if (lzma_easy_buffer_encode(1, LZMA_CHECK_CRC64, NULL, src, sizeof(src), out, &out_pos, sizeof(out)) != LZMA_OK)
        return 1;
    if (lzma_stream_buffer_decode(&memlimit, 0, NULL, out, &in_pos, out_pos, dec, &dec_pos, sizeof(dec)) != LZMA_OK)
        return 2;
    printf("xz liblzma=%s in=%zu out=%zu dec=%zu\n", lzma_version_string(), sizeof(src), out_pos, dec_pos);
    return (dec_pos == sizeof(src) && memcmp(src, dec, sizeof(src)) == 0) ? 0 : 3;
}
