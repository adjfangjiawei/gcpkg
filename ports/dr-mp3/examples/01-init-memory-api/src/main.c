#define DR_MP3_IMPLEMENTATION
#include <assert.h>
#include <dr_mp3.h>
#include <stdio.h>
int main(void) {
    drmp3 mp3;
    const unsigned char empty[] = {0, 0, 0, 0};
    drmp3_bool32 ok = drmp3_init_memory(&mp3, empty, sizeof(empty), NULL);
    assert(!ok);
    printf("dr-mp3 compiled and rejected non-MP3 buffer cleanly\n");
    return 0;
}
