#include <cassert>
#include <iostream>
#include "absl/debugging/stacktrace.h"
#include "absl/debugging/symbolize.h"
int main(int, char** argv) {
  absl::InitializeSymbolizer(argv[0]);
  void* frames[8];
  int n = absl::GetStackTrace(frames, 8, 0);
  assert(n >= 1);
  char buf[128] = {};
  absl::Symbolize(frames[0], buf, sizeof(buf));
  std::cout << "abseil_debugging OK frames=" << n << " top=" << buf << "\n";
  return 0;
}
