#define DR_MP3_IMPLEMENTATION
#include <dr_mp3.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    assert(drmp3_version_string() != NULL && strlen(drmp3_version_string()) > 0);
    drmp3 mp3;
    const unsigned char empty[16] = { 0 };
    drmp3_bool32 ok = drmp3_init_memory(&mp3, empty, sizeof(empty), NULL);
    assert(!ok);
    printf("dr_mp3 %s verified (rejected empty buffer cleanly)\n", drmp3_version_string());
    return 0;
}
