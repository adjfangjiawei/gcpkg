#include <hnswlib/hnswlib.h>
#include <iostream>

int main() {
    hnswlib::InnerProductSpace space(3);
    hnswlib::HierarchicalNSW<float> idx(&space, 10, 8, 50);
    float a[3]={1,0,0}, b[3]={0,1,0}, c[3]={0,0,1};
    idx.addPoint(a, 1); idx.addPoint(b, 2); idx.addPoint(c, 3);
    float q[3]={0.05f, 0.99f, 0.0f};
    auto res = idx.searchKnn(q, 1);
    if (res.top().second != 2) return 1;
    std::cout << "hnswlib InnerProduct OK: nearest=" << res.top().second << "\n";
    return 0;
}
