#include <cassert>
#include <iostream>
#include "absl/crc/crc32c.h"
int main() {
  auto c = absl::ComputeCrc32c("123456789");
  assert(static_cast<uint32_t>(c) == 0xe3069283u);
  std::cout << "abseil_crc OK crc=0x" << std::hex << static_cast<uint32_t>(c) << "\n";
  return 0;
}
