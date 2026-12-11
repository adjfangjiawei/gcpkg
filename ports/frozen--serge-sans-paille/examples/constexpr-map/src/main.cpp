#include <frozen/string.h>
#include <frozen/unordered_map.h>
#include <iostream>

constexpr frozen::unordered_map<frozen::string, int, 3> kStatus = {
    {"ok", 200},
    {"not_found", 404},
    {"error", 500},
};
static_assert(kStatus.at("ok") == 200, "compile-time lookup");

int main() {
    auto it = kStatus.find("not_found");
    if (it == kStatus.end() || it->second != 404) return 1;
    std::cout << "frozen constexpr unordered_map OK: not_found=" << it->second << "\n";
    return 0;
}
