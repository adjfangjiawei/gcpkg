#include <soxr.h>
#include <soxr-lsr.h>
#include <stdio.h>

int main(void) {
    printf("soxr umbrella core=%s lsr=%s\n", soxr_version(), src_get_version());
    return 0;
}
