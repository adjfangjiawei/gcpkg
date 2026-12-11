#include <sparsepp/spp.h>
#include <cstdio>
#include <string>

int main() {
    spp::sparse_hash_map<std::string, int> m;
    m["k1"] = 11;
    m["k2"] = 22;
    std::printf("sparsepp size=%zu sum=%d\n", m.size(), m["k1"] + m["k2"]);
    return (m.size() == 2 && m["k1"] + m["k2"] == 33) ? 0 : 1;
}
