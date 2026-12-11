#include <stdio.h>
#include <FLAC/stream_decoder.h>
#include <FLAC/format.h>

int main(void) {
    FLAC__StreamDecoder *dec = FLAC__stream_decoder_new();
    if (!dec) {
        fprintf(stderr, "FLAC__stream_decoder_new failed\n");
        return 1;
    }
    FLAC__stream_decoder_delete(dec);
    printf("libFLAC version=%s\n", FLAC__VERSION_STRING);
    return 0;
}
