#include <cassert>
#include <iostream>
#include <vector>
#include "absl/algorithm/container.h"
int main() {
  std::vector<int> v = {3, 1, 2};
  absl::c_sort(v);
  assert(v[0] == 1 && v[2] == 3 && absl::c_linear_search(v, 2));
  std::cout << "abseil_algorithm OK\n";
  return 0;
}
