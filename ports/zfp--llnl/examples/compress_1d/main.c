#include <zfp.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    double data[16];
    for (int i = 0; i < 16; ++i) data[i] = (double)i * 0.5;
    zfp_field *field = zfp_field_1d(data, zfp_type_double, 16);
    zfp_stream *zfp = zfp_stream_open(NULL);
    zfp_stream_set_rate(zfp, 16.0, zfp_type_double, 1, 0);
    size_t bufsize = zfp_stream_maximum_size(zfp, field);
    void *buf = malloc(bufsize);
    bitstream *bs = stream_open(buf, bufsize);
    zfp_stream_set_bit_stream(zfp, bs);
    zfp_stream_rewind(zfp);
    size_t zsize = zfp_compress(zfp, field);
    printf("zfp compressed %zu -> %zu bytes\n", sizeof(data), zsize);
    stream_close(bs);
    free(buf);
    zfp_stream_close(zfp);
    zfp_field_free(field);
    return zsize > 0 ? 0 : 1;
}
