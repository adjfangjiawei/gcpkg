#include <meshoptimizer.h>
#include <cstdio>

struct Vertex { float x, y, z; };

int main() {
    Vertex v[4] = { {0,0,0}, {1,0,0}, {0,1,0}, {0,0,0} };
    unsigned int remap[4] = {0};
    size_t unique = meshopt_generateVertexRemap(remap, nullptr, 4, v, 4, sizeof(Vertex));
    std::printf("meshoptimizer unique=%zu (from 4)\n", unique);
    return unique == 3 ? 0 : 1;
}
