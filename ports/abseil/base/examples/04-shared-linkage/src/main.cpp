#include <absl/base/log_severity.h>
#include <iostream>

int main() {
    std::cout << "Shared absl-base severity: "
              << absl::LogSeverityName(absl::LogSeverity::kError) << "\n";
    return 0;
}
