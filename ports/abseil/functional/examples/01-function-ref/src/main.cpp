#include <cassert>
#include <iostream>
#include "absl/functional/function_ref.h"
static int apply(absl::FunctionRef<int(int)> fn, int x) { return fn(x); }
int main() {
  int r = apply([](int v) { return v * 3; }, 14);
  assert(r == 42);
  std::cout << "abseil_functional OK r=" << r << "\n";
  return 0;
}
