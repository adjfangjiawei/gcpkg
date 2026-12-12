#include <mbedtls/sha256.h>
#include <mbedtls/ssl.h>
#include <mbedtls/version.h>
#include <mbedtls/x509.h>
#include <stdio.h>

int main(void) {
    char ver[32] = {0};
    mbedtls_version_get_string(ver);

    unsigned char digest[32] = {0};
    if (mbedtls_sha256((const unsigned char *)"gcpkg", 5, digest, 0) != 0) return 1;

    mbedtls_asn1_named_data *dn = NULL;
    if (mbedtls_x509_string_to_names(&dn, "CN=umbrella.gcpkg") != 0 || dn == NULL) return 2;
    mbedtls_asn1_free_named_data_list(&dn);

    mbedtls_ssl_config conf;
    mbedtls_ssl_config_init(&conf);
    if (mbedtls_ssl_config_defaults(&conf, MBEDTLS_SSL_IS_CLIENT,
                                    MBEDTLS_SSL_TRANSPORT_STREAM,
                                    MBEDTLS_SSL_PRESET_DEFAULT) != 0) return 3;
    mbedtls_ssl_config_free(&conf);

    printf("mbedtls umbrella OK version=%s sha256(gcpkg)=%02x%02x\n", ver, digest[0], digest[1]);
    return 0;
}
