#include <tsl/ordered_map.h>
#include <cassert>
#include <cstdio>
#include <string>
#include <vector>

int main() {
    tsl::ordered_map<std::string, int> m;
    m["third"] = 3;
    m["first"] = 1;
    m["second"] = 2;

    std::vector<std::string> keys;
    for (const auto &kv : m) keys.push_back(kv.first);
    assert(keys.size() == 3);
    assert(keys[0] == "third" && keys[1] == "first" && keys[2] == "second");
    assert(m.at("second") == 2);
    std::printf("tsl::ordered_map insertion order verified: %s, %s, %s\n",
                keys[0].c_str(), keys[1].c_str(), keys[2].c_str());
    return 0;
}
