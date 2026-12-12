#include <iostream>
#include "absl/base/call_once.h"
#include "absl/base/internal/raw_logging.h"
int main() {
  static absl::once_flag flag;
  int count = 0;
  absl::call_once(flag, [&] { ++count; });
  absl::call_once(flag, [&] { ++count; });
  ABSL_RAW_CHECK(count == 1, "call_once must execute once");
  std::cout << "abseil_base OK count=" << count << "\n";
  return 0;
}
