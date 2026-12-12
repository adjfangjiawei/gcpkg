#include <cassert>
#include <iostream>
#include "absl/memory/memory.h"
int main() {
  auto p = absl::make_unique<int>(77);
  assert(*p == 77);
  std::cout << "abseil_memory OK val=" << *p << "\n";
  return 0;
}
