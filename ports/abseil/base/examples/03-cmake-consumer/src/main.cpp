#include <absl/base/casts.h>
#include <absl/base/log_severity.h>
#include <cstdint>
#include <iostream>

int main() {
    double d = 1.25;
    auto u = absl::bit_cast<uint64_t>(d);
    std::cout << "CMake absl-base: " << absl::LogSeverityName(absl::LogSeverity::kWarning)
              << " u=0x" << std::hex << u << "\n";
    return 0;
}
