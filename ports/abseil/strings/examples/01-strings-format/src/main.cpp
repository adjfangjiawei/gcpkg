#include <cassert>
#include <iostream>
#include <vector>
#include "absl/strings/str_format.h"
#include "absl/strings/str_join.h"
#include "absl/strings/str_split.h"
int main() {
  std::vector<std::string> toks = absl::StrSplit("a,b,c", ',');
  auto s = absl::StrFormat("%s:%zu", absl::StrJoin(toks, "-"), toks.size());
  assert(s == "a-b-c:3");
  std::cout << "abseil_strings OK " << s << "\n";
  return 0;
}
