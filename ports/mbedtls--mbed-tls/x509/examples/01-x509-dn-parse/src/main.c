#include <mbedtls/asn1write.h>
#include <mbedtls/x509.h>
#include <mbedtls/x509_crt.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    mbedtls_asn1_named_data *names = NULL;
    int ret = mbedtls_x509_string_to_names(&names, "CN=gcpkg.dev,O=MbedTLS,C=US");
    if (ret != 0 || names == NULL) {
        fprintf(stderr, "mbedtls_x509_string_to_names failed: %d\n", ret);
        return 1;
    }
    int count = 0;
    for (mbedtls_asn1_named_data *cur = names; cur != NULL; cur = cur->next) {
        count++;
    }
    printf("mbedx509 parsed DN entries=%d\n", count);
    mbedtls_asn1_free_named_data_list(&names);
    return (count == 3) ? 0 : 2;
}
