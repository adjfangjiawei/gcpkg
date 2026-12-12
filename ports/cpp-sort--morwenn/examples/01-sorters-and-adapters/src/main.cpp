#include <algorithm>
#include <cassert>
#include <cpp-sort/sorters/pdq_sorter.h>
#include <cpp-sort/sorters/tim_sorter.h>
#include <iostream>
#include <vector>

int main() {
    std::vector<int> v{9, 1, 5, 3, 7, 2, 8, 4, 6};
    cppsort::pdq_sort(v);
    assert(std::is_sorted(v.begin(), v.end()) && v.front() == 1 && v.back() == 9);
    std::cout << "cpp-sort pdq_sort verified: first=" << v.front() << " last=" << v.back() << "\n";
    return 0;
}
