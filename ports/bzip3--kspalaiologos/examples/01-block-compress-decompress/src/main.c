#include <assert.h>
#include <libbz3.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    struct bz3_state *st = bz3_new(1024 * 1024);
    assert(st != NULL);
    const char *msg = "bzip3 high-ratio block compression test -- repeated text repeated text!";
    size_t n = strlen(msg);
    uint8_t buf[2048];
    memcpy(buf, msg, n);
    int32_t csize = bz3_encode_block(st, buf, (int32_t)n);
    assert(csize > 0);
    int32_t dsize = bz3_decode_block(st, buf, sizeof(buf), csize, (int32_t)n);
    assert(dsize == (int32_t)n && memcmp(buf, msg, n) == 0);
    printf("bzip3 block roundtrip %zu -> %d -> %d bytes (ver=%s)\n", n, csize, dsize, bz3_version());
    bz3_free(st);
    return 0;
}
