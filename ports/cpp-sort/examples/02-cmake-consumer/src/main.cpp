#include <cpp-sort/sorters/heap_sorter.h>
#include <iostream>
#include <vector>
int main() {
    std::vector<int> v{3, 1, 2}; cppsort::heap_sort(v);
    std::cout << "CMake cpp-sort min=" << v[0] << "\n";
    return 0;
}
