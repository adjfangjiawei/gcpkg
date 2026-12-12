#include <tsl/robin_map.h>
#include <cassert>
#include <cstdio>
#include <string>

int main() {
    tsl::robin_map<std::string, int> m = {{"one", 1}, {"two", 2}};
    m.emplace("three", 3);
    assert(m.size() == 3 && m.at("three") == 3);
    m.erase("two");
    assert(m.size() == 2 && m.find("two") == m.end());
    std::printf("tsl::robin_map verified: size=%zu three=%d\n", m.size(), m.at("three"));
    return 0;
}
