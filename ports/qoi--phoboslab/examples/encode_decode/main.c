#define QOI_IMPLEMENTATION
#include <qoi.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    unsigned char rgba[4 * 4 * 4];
    for (int i = 0; i < (int)sizeof(rgba); i++) rgba[i] = (unsigned char)(i * 7);
    qoi_desc desc = { 4, 4, 4, QOI_SRGB };
    int encoded_len = 0;
    void* encoded = qoi_encode(rgba, &desc, &encoded_len);
    if (!encoded || encoded_len <= 0) return 1;
    qoi_desc out_desc;
    void* decoded = qoi_decode(encoded, encoded_len, &out_desc, 4);
    int match = decoded && out_desc.width == 4 && out_desc.height == 4 && memcmp(rgba, decoded, sizeof(rgba)) == 0;
    free(encoded);
    free(decoded);
    printf("qoi encoded=%d bytes roundtrip=%d ok\n", encoded_len, match);
    return match ? 0 : 2;
}
