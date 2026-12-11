#include <robin_hood.h>
#include <cstdio>
#include <string>

int main() {
    robin_hood::unordered_flat_map<std::string, int> m;
    m["alpha"] = 1;
    m["beta"] = 2;
    std::printf("robin-hood size=%zu beta=%d\n", m.size(), m["beta"]);
    return (m.size() == 2 && m["beta"] == 2) ? 0 : 1;
}
