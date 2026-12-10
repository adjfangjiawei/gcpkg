#include <hnswlib/hnswlib.h>
#include <iostream>
#include <vector>

int main() {
    const int dim = 4, n = 50;
    hnswlib::L2Space space(dim);
    hnswlib::HierarchicalNSW<float> idx(&space, n, 16, 100);
    for (int i = 0; i < n; ++i) {
        float pt[4] = {float(i), float(i * 2), 0.f, 0.f};
        idx.addPoint(pt, i);
    }
    float query[4] = {10.1f, 20.0f, 0.f, 0.f};
    auto res = idx.searchKnn(query, 1);
    if (res.empty() || res.top().second != 10) return 1;
    std::cout << "hnswlib L2 KNN OK: nearest=" << res.top().second
              << " dist=" << res.top().first << "\n";
    return 0;
}
