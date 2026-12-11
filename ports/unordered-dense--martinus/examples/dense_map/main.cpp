#include <ankerl/unordered_dense.h>
#include <cstdio>
#include <string>

int main() {
    ankerl::unordered_dense::map<std::string, int> m;
    m["a"] = 100;
    m["b"] = 200;
    std::printf("unordered-dense size=%zu sum=%d\n", m.size(), m["a"] + m["b"]);
    return m["a"] + m["b"] == 300 ? 0 : 1;
}
