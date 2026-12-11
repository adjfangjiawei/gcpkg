#include <speex/speex.h>
#include <stdio.h>

int main(void) {
    void* enc = speex_encoder_init(&speex_nb_mode);
    int frame_size = 0;
    speex_encoder_ctl(enc, SPEEX_GET_FRAME_SIZE, &frame_size);
    SpeexBits bits;
    speex_bits_init(&bits);
    short pcm[160] = {0};
    speex_encode_int(enc, pcm, &bits);
    int nbytes = speex_bits_nbytes(&bits);
    printf("speex nb frame_size=%d encoded_bytes=%d\n", frame_size, nbytes);
    speex_bits_destroy(&bits);
    speex_encoder_destroy(enc);
    return (frame_size == 160 && nbytes > 0) ? 0 : 1;
}
