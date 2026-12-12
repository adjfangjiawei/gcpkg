#include <assert.h>
#include <openssl/ssl.h>
#include <stdio.h>

int main(void) {
    SSL_CTX *ctx = SSL_CTX_new(TLS_client_method());
    assert(ctx != NULL);
    assert(SSL_CTX_set_min_proto_version(ctx, TLS1_2_VERSION) == 1);
    SSL *ssl = SSL_new(ctx);
    assert(ssl != NULL);
    printf("boringssl-ssl OK min_proto=0x%04x\n", SSL_CTX_get_min_proto_version(ctx));
    SSL_free(ssl);
    SSL_CTX_free(ctx);
    return 0;
}
