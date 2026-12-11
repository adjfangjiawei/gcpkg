#include <mapbox/earcut.hpp>
#include <array>
#include <iostream>
#include <vector>

int main() {
    using Point = std::array<double, 2>;
    std::vector<std::vector<Point>> polygon = {
        {{0, 0}, {100, 0}, {100, 100}, {0, 100}},
        {{25, 25}, {75, 25}, {75, 75}, {25, 75}}
    };
    std::vector<uint32_t> indices = mapbox::earcut<uint32_t>(polygon);
    if (indices.size() != 24) return 1;
    std::cout << "earcut-hpp polygon with hole OK: triangles=" << (indices.size() / 3) << "\n";
    return 0;
}
