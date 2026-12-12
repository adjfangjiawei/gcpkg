#include <cassert>
#include <iostream>
#include "absl/status/statusor.h"
static absl::StatusOr<int> safe_div(int a, int b) {
  if (b == 0) return absl::InvalidArgumentError("division by zero");
  return a / b;
}
int main() {
  auto ok = safe_div(42, 6);
  auto err = safe_div(42, 0);
  assert(ok.ok() && *ok == 7 && !err.ok() && absl::IsInvalidArgument(err.status()));
  std::cout << "abseil_status OK val=" << *ok << "\n";
  return 0;
}
