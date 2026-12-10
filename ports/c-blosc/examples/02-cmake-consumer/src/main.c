#include <blosc.h>
#include <stdio.h>
int main(void) {
    blosc_init();
    printf("CMake c-blosc compressors: %s\n", blosc_list_compressors());
    blosc_destroy();
    return 0;
}
