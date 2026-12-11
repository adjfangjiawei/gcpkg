#include <libtasn1.h>
#include <stdio.h>

int main(void) {
    unsigned char der[16];
    int len = sizeof(der);
    asn1_octet_der((const unsigned char *)"gcpkg", 5, der, &len);
    unsigned char out[16];
    int out_len = sizeof(out), ret_len = 0;
    int rc = asn1_get_octet_der(der, len, &ret_len, out, sizeof(out), &out_len);
    printf("libtasn1 %s der_len=%d rc=%d out=%.*s\n", asn1_check_version(NULL), len, rc, out_len, out);
    return (rc == ASN1_SUCCESS && out_len == 5) ? 0 : 1;
}
