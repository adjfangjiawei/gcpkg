#include <tsl/sparse_map.h>
#include <cstdio>
#include <string>

int main() {
    tsl::sparse_map<std::string, int> m;
    m["x"] = 10;
    m["y"] = 20;
    std::printf("sparse-map size=%zu sum=%d\n", m.size(), m["x"] + m["y"]);
    return (m.size() == 2 && m["x"] + m["y"] == 30) ? 0 : 1;
}
