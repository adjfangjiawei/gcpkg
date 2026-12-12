#include <lodepng.h>
#include <lodepng_util.h>
#include <cassert>
#include <cstdio>
#include <string>
#include <vector>

int main() {
    std::vector<unsigned char> img(4 * 4 * 4, 200), png;
    assert(lodepng::encode(png, img, 4, 4) == 0);

    std::vector<std::string> names[3];
    std::vector<std::vector<unsigned char>> data[3];
    unsigned err = lodepng::getChunks(names, data, png);
    assert(err == 0);
    size_t total_chunks = names[0].size() + names[1].size() + names[2].size();
    std::printf("lodepng_util inspected PNG (%zu bytes, ancillary chunks=%zu)\n",
                png.size(), total_chunks);
    return 0;
}
