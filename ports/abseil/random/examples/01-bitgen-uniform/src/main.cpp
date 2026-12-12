#include <cassert>
#include <iostream>
#include "absl/random/random.h"
int main() {
  absl::BitGen gen;
  int x = absl::Uniform(gen, 10, 20);
  assert(x >= 10 && x < 20);
  std::cout << "abseil_random OK x=" << x << "\n";
  return 0;
}
