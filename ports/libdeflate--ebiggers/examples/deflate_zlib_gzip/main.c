#include <libdeflate.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *msg = "gcpkg libdeflate compression test! gcpkg libdeflate compression test!";
    size_t len = strlen(msg);
    struct libdeflate_compressor *c = libdeflate_alloc_compressor(6);
    struct libdeflate_decompressor *d = libdeflate_alloc_decompressor();
    if (!c || !d) return 1;
    unsigned char comp[256], out[256];
    size_t clen = libdeflate_gzip_compress(c, msg, len, comp, sizeof(comp));
    size_t dlen = 0;
    enum libdeflate_result r = libdeflate_gzip_decompress(d, comp, clen, out, sizeof(out), &dlen);
    uint32_t crc = libdeflate_crc32(0, msg, len);
    printf("in=%zu gzip=%zu out=%zu crc=0x%08x\n", len, clen, dlen, crc);
    libdeflate_free_compressor(c);
    libdeflate_free_decompressor(d);
    return (r == LIBDEFLATE_SUCCESS && dlen == len && memcmp(msg, out, len) == 0) ? 0 : 2;
}
