#include <cassert>
#include <iostream>
#include <string>
#include "absl/container/btree_map.h"
#include "absl/container/flat_hash_map.h"
int main() {
  absl::flat_hash_map<std::string, int> hm = {{"x", 10}, {"y", 20}};
  absl::btree_map<int, std::string> bm = {{2, "b"}, {1, "a"}};
  assert(hm["x"] + hm["y"] == 30 && bm.begin()->second == "a");
  std::cout << "abseil_container OK sum=" << (hm["x"] + hm["y"]) << "\n";
  return 0;
}
