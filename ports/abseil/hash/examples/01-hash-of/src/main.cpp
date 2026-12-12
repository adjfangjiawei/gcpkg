#include <cassert>
#include <iostream>
#include <string>
#include "absl/hash/hash.h"
int main() {
  auto h1 = absl::HashOf(std::string("gcpkg"), 2024);
  auto h2 = absl::HashOf(std::string("gcpkg"), 2024);
  assert(h1 == h2);
  std::cout << "abseil_hash OK hash=" << h1 << "\n";
  return 0;
}
