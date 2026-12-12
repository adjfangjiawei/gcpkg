#include <iostream>
#include "absl/meta/type_traits.h"
int main() {
  static_assert(absl::conjunction<std::is_integral<int>, std::is_signed<int>>::value, "meta");
  static_assert(absl::negation<std::is_floating_point<int>>::value, "meta");
  std::cout << "abseil_meta OK\n";
  return 0;
}
