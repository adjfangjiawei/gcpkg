#include <immer/map.hpp>
#include <iostream>
#include <string>

int main() {
    immer::map<std::string, int> m0;
    auto m1 = m0.set("a", 1).set("b", 2);
    auto m2 = m1.set("a", 42);
    if (m1["a"] != 1 || m2["a"] != 42) return 1;
    std::cout << "immer map OK: m1[a]=" << m1["a"] << " m2[a]=" << m2["a"] << "\n";
    return 0;
}
