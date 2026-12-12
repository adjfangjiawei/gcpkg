#include <iostream>
#include "absl/log/initialize.h"
#include "absl/log/log.h"
int main() {
  absl::InitializeLog();
  LOG(INFO) << "abseil_log hello";
  std::cout << "abseil_log OK\n";
  return 0;
}
