#include <tsl/sparse_map.h>
#include <cassert>
#include <cstdio>
#include <string>

int main() {
    tsl::sparse_map<std::string, int> m;
    m["x"] = 10;
    m["y"] = 20;
    assert(m.size() == 2 && m.at("x") + m.at("y") == 30);
    std::printf("tsl::sparse_map verified: size=%zu sum=%d\n", m.size(), m["x"] + m["y"]);
    return 0;
}
