#include <cassert>
#include <iostream>
#include "absl/flags/flag.h"
#include "absl/flags/parse.h"
ABSL_FLAG(int, port, 8080, "Server port");
int main(int argc, char** argv) {
  absl::ParseCommandLine(argc, argv);
  assert(absl::GetFlag(FLAGS_port) == 8080);
  std::cout << "abseil_flags OK port=" << absl::GetFlag(FLAGS_port) << "\n";
  return 0;
}
