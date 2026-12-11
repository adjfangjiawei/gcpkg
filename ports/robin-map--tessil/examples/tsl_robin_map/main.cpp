#include <tsl/robin_map.h>
#include <cstdio>
#include <string>

int main() {
    tsl::robin_map<std::string, int> m = {{"one", 1}, {"two", 2}};
    m.emplace("three", 3);
    std::printf("tsl::robin_map size=%zu three=%d\n", m.size(), m.at("three"));
    return (m.size() == 3 && m.at("three") == 3) ? 0 : 1;
}
