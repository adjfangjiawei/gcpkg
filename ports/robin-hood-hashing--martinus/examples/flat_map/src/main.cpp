#include <robin_hood.h>
#include <cassert>
#include <cstdio>
#include <string>

int main() {
    robin_hood::unordered_flat_map<std::string, int> m;
    m["alpha"] = 1;
    m["beta"] = 2;
    assert(m.size() == 2 && m.at("beta") == 2);
    std::printf("robin_hood::unordered_flat_map verified: size=%zu beta=%d\n", m.size(), m["beta"]);
    return 0;
}
