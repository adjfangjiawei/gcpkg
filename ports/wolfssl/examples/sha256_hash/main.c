#include <wolfssl/options.h>
#include <wolfssl/wolfcrypt/sha256.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    wc_Sha256 sha;
    byte digest[WC_SHA256_DIGEST_SIZE];
    const char *msg = "gcpkg-wolfssl";
    if (wc_InitSha256(&sha) != 0) return 1;
    if (wc_Sha256Update(&sha, (const byte *)msg, (word32)strlen(msg)) != 0) return 2;
    if (wc_Sha256Final(&sha, digest) != 0) return 3;
    printf("wolfssl sha256=%02x%02x%02x%02x\n", digest[0], digest[1], digest[2], digest[3]);
    return 0;
}
