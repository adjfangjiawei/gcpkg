#include <absl/base/internal/raw_logging.h>
#include <absl/base/log_severity.h>
#include <iostream>

int main() {
    absl::LogSeverity sev = absl::LogSeverity::kInfo;
    std::cout << "Severity name: " << absl::LogSeverityName(sev) << "\n";
    ABSL_RAW_LOG(INFO, "absl-base raw logging works: %d", 42);
    return 0;
}
