#define MINIAUDIO_IMPLEMENTATION
#include <miniaudio.h>
#include <stdio.h>

int main(void) {
    ma_waveform_config cfg = ma_waveform_config_init(ma_format_f32, 1, 48000, ma_waveform_type_sine, 0.5, 440.0);
    ma_waveform wave;
    if (ma_waveform_init(&cfg, &wave) != MA_SUCCESS) return 1;
    float pcm[64];
    ma_uint64 read = 0;
    ma_waveform_read_pcm_frames(&wave, pcm, 64, &read);
    printf("miniaudio %s read_frames=%llu\n", ma_version_string(), (unsigned long long)read);
    ma_waveform_uninit(&wave);
    return read == 64 ? 0 : 2;
}
