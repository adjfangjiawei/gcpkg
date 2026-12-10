#define DR_WAV_IMPLEMENTATION
#include <dr_wav.h>
#include <stdio.h>

int main(void) {
    printf("dr-wav CMake consumer OK: version=%s\n", drwav_version_string());
    return 0;
}
