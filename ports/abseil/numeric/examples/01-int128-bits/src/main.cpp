#include <cassert>
#include <iostream>
#include "absl/numeric/bits.h"
#include "absl/numeric/int128.h"
int main() {
  absl::uint128 v = absl::MakeUint128(2, 5);
  assert(absl::Uint128High64(v) == 2 && absl::Uint128Low64(v) == 5 && absl::popcount(0b10110u) == 3);
  std::cout << "abseil_numeric OK\n";
  return 0;
}
