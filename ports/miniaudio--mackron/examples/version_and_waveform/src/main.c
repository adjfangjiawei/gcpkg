#define MINIAUDIO_IMPLEMENTATION
#include <miniaudio.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    /* Synthesize a 440 Hz sine waveform at 48 kHz and verify RMS energy. */
    ma_waveform_config cfg = ma_waveform_config_init(
        ma_format_f32, 1, 48000, ma_waveform_type_sine, 0.5, 440.0);
    ma_waveform wave;
    assert(ma_waveform_init(&cfg, &wave) == MA_SUCCESS);

    float pcm[256] = { 0 };
    ma_uint64 frames_read = 0;
    assert(ma_waveform_read_pcm_frames(&wave, pcm, 256, &frames_read) == MA_SUCCESS);
    assert(frames_read == 256);

    double sum_sq = 0.0;
    for (ma_uint64 i = 0; i < frames_read; ++i) sum_sq += (double)pcm[i] * (double)pcm[i];
    double rms = sqrt(sum_sq / (double)frames_read);
    assert(rms > 0.2 && rms < 0.5);

    printf("miniaudio %s: synthesized %llu frames (rms=%.4f)\n",
           ma_version_string(), (unsigned long long)frames_read, rms);
    ma_waveform_uninit(&wave);
    return 0;
}
