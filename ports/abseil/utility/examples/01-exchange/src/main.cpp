#include <cassert>
#include <iostream>
#include "absl/utility/utility.h"
int main() {
  int x = 10;
  int old = absl::exchange(x, 20);
  assert(old == 10 && x == 20);
  std::cout << "abseil_utility OK\n";
  return 0;
}
