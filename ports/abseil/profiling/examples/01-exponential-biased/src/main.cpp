#include <cassert>
#include <iostream>
#include "absl/profiling/internal/exponential_biased.h"
int main() {
  absl::profiling_internal::ExponentialBiased eb;
  int64_t stride = eb.GetStride(64);
  assert(stride > 0);
  std::cout << "abseil_profiling OK stride=" << stride << "\n";
  return 0;
}
