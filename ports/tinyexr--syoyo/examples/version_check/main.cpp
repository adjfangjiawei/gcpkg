#define TINYEXR_IMPLEMENTATION
#include <tinyexr.h>
#include <cstdio>

int main() {
    EXRHeader hdr;
    InitEXRHeader(&hdr);
    std::printf("tinyexr header initialized num_channels=%d\n", hdr.num_channels);
    return hdr.num_channels == 0 ? 0 : 1;
}
