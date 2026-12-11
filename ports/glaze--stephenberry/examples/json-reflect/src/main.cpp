#include <glaze/glaze.hpp>
#include <iostream>
#include <string>
#include <vector>

struct Config {
    std::string name;
    int port{};
    std::vector<int> ids;
};

int main() {
    Config src{"gcpkg", 8080, {1, 2, 3}};
    std::string json{};
    if (auto ec = glz::write_json(src, json); ec) return 1;
    Config dst{};
    if (auto ec = glz::read_json(dst, json); ec) return 2;
    if (dst.name != "gcpkg" || dst.port != 8080 || dst.ids.size() != 3) return 3;
    std::cout << "glaze JSON roundtrip OK: " << json << "\n";
    return 0;
}
