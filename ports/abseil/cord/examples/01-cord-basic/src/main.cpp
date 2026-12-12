#include <cassert>
#include <iostream>
#include "absl/strings/cord.h"
int main() {
  absl::Cord c("atomic-");
  c.Append("cord-");
  c.Append(std::string(2048, 'x'));
  assert(c.size() == 2060);
  std::cout << "abseil_cord OK len=" << c.size() << "\n";
  return 0;
}
