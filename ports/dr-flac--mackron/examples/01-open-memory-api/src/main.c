#define DR_FLAC_IMPLEMENTATION
#include <assert.h>
#include <dr_flac.h>
#include <stdio.h>
int main(void) {
    const unsigned char bad[] = {0, 1, 2, 3};
    drflac *f = drflac_open_memory(bad, sizeof(bad), NULL);
    assert(f == NULL);
    printf("dr-flac compiled and rejected non-FLAC buffer cleanly\n");
    return 0;
}
