#include <lodepng.h>
#include <lodepng_util.h>
#include <cassert>
#include <cstdio>
#include <string>
#include <vector>

int main() {
    const unsigned W = 4, H = 4;
    std::vector<unsigned char> img(W * H * 4, 200), png;
    assert(lodepng::encode(png, img, W, H) == 0);

    /* 1. Enumerate all PNG chunks (IHDR, IDAT, IEND, etc.) and verify structure. */
    std::vector<std::string> chunkNames;
    std::vector<size_t> chunkSizes;
    assert(lodepng::getChunkInfo(chunkNames, chunkSizes, png) == 0);
    assert(chunkNames.size() >= 3 && chunkNames.front() == "IHDR" && chunkNames.back() == "IEND");

    /* 2. Extract ancillary chunks by placement slot. */
    std::vector<std::string> ancNames[3];
    std::vector<std::vector<unsigned char>> ancData[3];
    assert(lodepng::getChunks(ancNames, ancData, png) == 0);

    /* 3. Inspect per-scanline PNG filter types. */
    std::vector<unsigned char> filters;
    assert(lodepng::getFilterTypes(filters, png) == 0 && filters.size() == H);

    std::printf("lodepng_util inspected PNG (%zu bytes, %zu chunks, %zu scanline filters)\n",
                png.size(), chunkNames.size(), filters.size());
    return 0;
}
