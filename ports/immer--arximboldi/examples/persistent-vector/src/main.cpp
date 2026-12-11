#include <immer/vector.hpp>
#include <iostream>

int main() {
    immer::vector<int> v0;
    auto v1 = v0.push_back(10).push_back(20).push_back(30);
    auto v2 = v1.set(1, 99);
    if (v1[1] != 20 || v2[1] != 99 || v2.size() != 3) return 1;
    std::cout << "immer persistent vector OK: v1[1]=" << v1[1] << " v2[1]=" << v2[1] << "\n";
    return 0;
}
