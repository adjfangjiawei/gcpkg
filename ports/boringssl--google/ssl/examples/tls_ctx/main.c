#include <openssl/ssl.h>
#include <stdio.h>

int main(void) {
    SSL_CTX *ctx = SSL_CTX_new(TLS_client_method());
    if (!ctx) return 1;
    SSL_CTX_free(ctx);
    printf("boringssl-ssl ctx ok\n");
    return 0;
}
