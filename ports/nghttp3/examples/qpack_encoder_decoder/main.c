#include <nghttp3/nghttp3.h>
#include <stdio.h>

int main(void) {
    const nghttp3_info *info = nghttp3_version(0);
    nghttp3_qpack_encoder *enc = NULL;
    int rc = nghttp3_qpack_encoder_new(&enc, 4096, NULL);
    printf("nghttp3 %s qpack_new rc=%d\n", info ? info->version_str : "?", rc);
    if (enc) nghttp3_qpack_encoder_del(enc);
    return (info && rc == 0) ? 0 : 1;
}
