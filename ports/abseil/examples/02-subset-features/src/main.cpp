#include <cassert>
#include <iostream>
#include "absl/container/flat_hash_map.h"
#include "absl/status/statusor.h"
#include "absl/strings/cord.h"
#include "absl/strings/str_cat.h"

int main() {
  absl::flat_hash_map<std::string, int> m = {{"subset", 42}};
  absl::Cord c(absl::StrCat("val=", m["subset"]));
  absl::StatusOr<std::string> res = std::string(c);
  assert(res.ok() && *res == "val=42");
  std::cout << "abseil_subset OK " << *res << "\n";
  return 0;
}
