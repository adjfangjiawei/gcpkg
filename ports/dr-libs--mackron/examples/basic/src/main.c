#define DR_WAV_IMPLEMENTATION
#define DR_MP3_IMPLEMENTATION
#define DR_FLAC_IMPLEMENTATION
#include <dr_wav.h>
#include <dr_mp3.h>
#include <dr_flac.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    /* Encode & decode a short mono 16-bit PCM WAV buffer in memory. */
    drwav_data_format fmt = { drwav_container_riff, DR_WAVE_FORMAT_PCM, 1, 44100, 16 };
    void *buf = NULL;
    size_t sz = 0;
    drwav w;
    assert(drwav_init_memory_write(&w, &buf, &sz, &fmt, NULL));
    drwav_int16 pcm[64];
    for (int i = 0; i < 64; ++i) pcm[i] = (drwav_int16)(i * 256);
    assert(drwav_write_pcm_frames(&w, 64, pcm) == 64);
    drwav_uninit(&w);

    drwav r;
    assert(drwav_init_memory(&r, buf, sz, NULL));
    drwav_int16 out[64] = { 0 };
    assert(drwav_read_pcm_frames_s16(&r, 64, out) == 64);
    assert(memcmp(pcm, out, sizeof(pcm)) == 0);
    drwav_uninit(&r);
    drwav_free(buf, NULL);

    assert(strlen(drwav_version_string()) > 0);
    assert(strlen(drmp3_version_string()) > 0);
    assert(strlen(drflac_version_string()) > 0);
    printf("dr_libs OK: wav=%s mp3=%s flac=%s (64-frame WAV roundtrip=%zu bytes)\n",
           drwav_version_string(), drmp3_version_string(), drflac_version_string(), sz);
    return 0;
}
