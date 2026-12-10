#include <gflags/gflags.h>
#include <iostream>

DEFINE_int32(threads, 4, "Worker thread count");
static bool validate_threads(const char *, gflags::int32 val) {
    return val > 0 && val <= 256;
}
DEFINE_validator(threads, &validate_threads);

int main() {
    std::string ok = gflags::SetCommandLineOption("threads", "8");
    std::string bad = gflags::SetCommandLineOption("threads", "-1");
    if (FLAGS_threads != 8 || !bad.empty()) return 1;
    std::cout << "gflags validator OK: threads=" << FLAGS_threads << " msg=" << ok;
    gflags::ShutDownCommandLineFlags();
    return 0;
}
