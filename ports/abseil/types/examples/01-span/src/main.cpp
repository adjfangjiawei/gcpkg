#include <cassert>
#include <iostream>
#include <vector>
#include "absl/types/span.h"
int main() {
  std::vector<int> v = {4, 5, 6};
  absl::Span<const int> s(v);
  assert(s.size() == 3 && s[1] == 5);
  std::cout << "abseil_types OK\n";
  return 0;
}
