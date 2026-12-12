#include <cassert>
#include <iostream>
#include "absl/time/clock.h"
#include "absl/time/time.h"
int main() {
  absl::Duration d = absl::Seconds(5) + absl::Milliseconds(250);
  assert(absl::ToInt64Milliseconds(d) == 5250 && absl::Now() > absl::UnixEpoch());
  std::cout << "abseil_time OK " << absl::FormatDuration(d) << "\n";
  return 0;
}
