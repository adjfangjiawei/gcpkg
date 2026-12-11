#include <tsl/ordered_map.h>
#include <cstdio>
#include <string>

int main() {
    tsl::ordered_map<std::string, int> m;
    m["third"] = 3;
    m["first"] = 1;
    m["second"] = 2;
    std::printf("ordered-map first_key=%s size=%zu\n", m.begin()->first.c_str(), m.size());
    return (m.size() == 3 && m.begin()->first == "third") ? 0 : 1;
}
