#include <opus/opus.h>
#include <stdio.h>

int main(void) {
    int err = 0;
    OpusEncoder *enc = opus_encoder_create(48000, 1, OPUS_APPLICATION_AUDIO, &err);
    OpusDecoder *dec = opus_decoder_create(48000, 1, &err);
    if (!enc || !dec) return 1;
    opus_int16 pcm[960] = {0}, out[960] = {0};
    for (int i = 0; i < 960; ++i) pcm[i] = (opus_int16)((i * 100) % 10000);
    unsigned char pkt[512];
    int nb = opus_encode(enc, pcm, 960, pkt, sizeof(pkt));
    int ns = opus_decode(dec, pkt, nb, out, 960, 0);
    printf("%s encoded=%d decoded=%d\n", opus_get_version_string(), nb, ns);
    opus_encoder_destroy(enc);
    opus_decoder_destroy(dec);
    return (nb > 0 && ns == 960) ? 0 : 2;
}
