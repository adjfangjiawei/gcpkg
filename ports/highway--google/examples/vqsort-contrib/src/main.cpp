#include <hwy/contrib/sort/vqsort.h>
#include <algorithm>
#include <iostream>
#include <vector>

int main() {
    std::vector<int32_t> v = {42, 7, 19, 3, 99, 1, 55, 12};
    hwy::VQSort(v.data(), v.size(), hwy::SortAscending());
    if (!std::is_sorted(v.begin(), v.end()) || v.front() != 1 || v.back() != 99) return 1;
    std::cout << "highway VQSort OK: first=" << v.front() << " last=" << v.back() << "\n";
    return 0;
}
