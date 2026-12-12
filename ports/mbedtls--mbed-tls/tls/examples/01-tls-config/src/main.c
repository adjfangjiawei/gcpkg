#include <mbedtls/ssl.h>
#include <stdio.h>

int main(void) {
    mbedtls_ssl_config conf;
    mbedtls_ssl_context ssl;
    mbedtls_ssl_config_init(&conf);
    mbedtls_ssl_init(&ssl);

    int ret = mbedtls_ssl_config_defaults(
        &conf,
        MBEDTLS_SSL_IS_CLIENT,
        MBEDTLS_SSL_TRANSPORT_STREAM,
        MBEDTLS_SSL_PRESET_DEFAULT);
    if (ret != 0) {
        fprintf(stderr, "mbedtls_ssl_config_defaults failed: %d\n", ret);
        return 1;
    }
    const int *suites = mbedtls_ssl_list_ciphersuites();
    int count = 0;
    while (suites && suites[count] != 0) {
        count++;
    }
    printf("mbedtls client config OK ciphersuites=%d\n", count);

    mbedtls_ssl_free(&ssl);
    mbedtls_ssl_config_free(&conf);
    return (count > 0) ? 0 : 2;
}
