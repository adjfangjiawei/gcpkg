#include <assert.h>
#include <bzlib.h>
#include <stdio.h>
#include <string.h>
int main(void) {
    char in[] = "streaming bzip2 chunks!";
    char out[256];
    bz_stream strm = {0};
    assert(BZ2_bzCompressInit(&strm, 1, 0, 0) == BZ_OK);
    strm.next_in = in; strm.avail_in = (unsigned int)strlen(in);
    strm.next_out = out; strm.avail_out = sizeof(out);
    assert(BZ2_bzCompress(&strm, BZ_FINISH) == BZ_STREAM_END);
    unsigned int clen = sizeof(out) - strm.avail_out;
    BZ2_bzCompressEnd(&strm);
    printf("libbz2 streaming compressed=%u bytes\n", clen);
    return 0;
}
