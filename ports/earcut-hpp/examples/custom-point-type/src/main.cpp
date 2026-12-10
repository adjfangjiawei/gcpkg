#include <mapbox/earcut.hpp>
#include <iostream>
#include <vector>

struct Vec2 { float x, y; };

namespace mapbox { namespace util {
template <> struct nth<0, Vec2> { static float get(const Vec2 &p) { return p.x; } };
template <> struct nth<1, Vec2> { static float get(const Vec2 &p) { return p.y; } };
}}

int main() {
    std::vector<std::vector<Vec2>> concave = {
        {{0,0}, {4,0}, {4,4}, {2,1}, {0,4}}
    };
    auto idx = mapbox::earcut<uint16_t>(concave);
    if (idx.size() != 9) return 1;
    std::cout << "earcut-hpp custom Vec2 OK: triangles=" << (idx.size() / 3) << "\n";
    return 0;
}
