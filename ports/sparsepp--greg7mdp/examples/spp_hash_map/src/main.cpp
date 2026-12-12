#include <sparsepp/spp.h>
#include <cassert>
#include <cstdio>
#include <string>

int main() {
    spp::sparse_hash_map<std::string, int> m;
    m["k1"] = 11;
    m["k2"] = 22;
    assert(m.size() == 2 && m["k1"] + m["k2"] == 33);
    spp::sparse_hash_set<int> s;
    s.insert(7);
    assert(s.count(7) == 1);
    std::printf("sparsepp verified: map_sum=%d set_has_7=%zu\n", m["k1"] + m["k2"], s.count(7));
    return 0;
}
