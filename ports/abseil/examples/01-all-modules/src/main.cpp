#include <cassert>
#include <iostream>
#include <string>
#include <vector>

#include "absl/base/options.h"
#include "absl/container/btree_map.h"
#include "absl/container/flat_hash_map.h"
#include "absl/crc/crc32c.h"
#include "absl/flags/flag.h"
#include "absl/flags/parse.h"
#include "absl/hash/hash.h"
#include "absl/log/initialize.h"
#include "absl/log/log.h"
#include "absl/numeric/int128.h"
#include "absl/random/random.h"
#include "absl/status/statusor.h"
#include "absl/strings/cord.h"
#include "absl/strings/str_format.h"
#include "absl/strings/str_join.h"
#include "absl/synchronization/mutex.h"
#include "absl/time/clock.h"
#include "absl/time/time.h"

ABSL_FLAG(int, repeat, 2, "Number of greetings");

static absl::StatusOr<std::string> build_greeting(int n) {
  if (n <= 0) return absl::InvalidArgumentError("repeat must be positive");
  std::vector<std::string> parts;
  for (int i = 0; i < n; ++i) parts.push_back(absl::StrFormat("hello#%d", i + 1));
  return absl::StrJoin(parts, ",");
}

int main(int argc, char** argv) {
  absl::ParseCommandLine(argc, argv);
  absl::InitializeLog();
  static_assert(ABSL_OPTION_USE_STD_STRING_VIEW == 1, "options.h must be C++17 pinned");
  static_assert(ABSL_OPTION_USE_STD_OPTIONAL == 1, "options.h must be C++17 pinned");

  auto greeting = build_greeting(absl::GetFlag(FLAGS_repeat));
  assert(greeting.ok());

  absl::Cord cord(*greeting);
  cord.Append("|cord");
  absl::flat_hash_map<std::string, int> fhm = {{"a", 1}, {"b", 2}};
  absl::btree_map<int, std::string> btm = {{2, "two"}, {1, "one"}};
  assert(fhm["a"] + fhm["b"] == 3 && btm.begin()->second == "one");

  absl::Mutex mu;
  {
    absl::MutexLock lock(&mu);
    assert(static_cast<uint32_t>(absl::ComputeCrc32c(cord.Flatten())) != 0);
  }
  absl::uint128 big = absl::MakeUint128(1, 42);
  absl::BitGen gen;
  int r = absl::Uniform(gen, 1, 100);
  assert(r >= 1 && r < 100 && absl::Now() > absl::UnixEpoch());
  std::cout << "abseil_all_modules OK cord=" << cord << " hash=" << absl::HashOf(cord, big) << "\n";
  return 0;
}
