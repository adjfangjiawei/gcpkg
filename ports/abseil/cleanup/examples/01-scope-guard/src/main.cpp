#include <cassert>
#include <iostream>
#include "absl/cleanup/cleanup.h"
int main() {
  int cleaned = 0;
  { auto g = absl::MakeCleanup([&] { cleaned = 42; }); }
  assert(cleaned == 42);
  std::cout << "abseil_cleanup OK\n";
  return 0;
}
