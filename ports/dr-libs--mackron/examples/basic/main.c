#include <stdio.h>
#define DR_WAV_IMPLEMENTATION
#include <dr_wav.h>
#define DR_MP3_IMPLEMENTATION
#include <dr_mp3.h>
#define DR_FLAC_IMPLEMENTATION
#include <dr_flac.h>

int main(void) {
    printf("dr_libs umbrella: wav=%s mp3=%s flac=%s\n",
           drwav_version_string(), drmp3_version_string(), drflac_version_string());
    return 0;
}
