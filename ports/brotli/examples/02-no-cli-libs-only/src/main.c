#include <brotli/decode.h>
#include <brotli/encode.h>
#include <stdio.h>
int main(void) {
    printf("brotli[no-cli] enc=0x%x dec=0x%x\n", BrotliEncoderVersion(), BrotliDecoderVersion());
    return 0;
}
