#include <base/strings/stringprintf.h>
#include <cstdio>
#include <string>

int main() {
    std::string s = base::StringPrintf("gcpkg-%d", 2026);
    std::printf("mini-chromium StringPrintf=%s\n", s.c_str());
    return s == "gcpkg-2026" ? 0 : 1;
}
