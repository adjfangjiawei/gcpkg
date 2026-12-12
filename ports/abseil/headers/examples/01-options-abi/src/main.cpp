#include <iostream>
#include "absl/base/options.h"
#include "absl/base/config.h"
int main() {
  static_assert(ABSL_OPTION_USE_STD_ANY == 1, "options.h ANY pinned");
  static_assert(ABSL_OPTION_USE_STD_OPTIONAL == 1, "options.h OPTIONAL pinned");
  static_assert(ABSL_OPTION_USE_STD_STRING_VIEW == 1, "options.h STRING_VIEW pinned");
  static_assert(ABSL_OPTION_USE_STD_VARIANT == 1, "options.h VARIANT pinned");
  std::cout << "abseil_headers OK\n";
  return 0;
}
