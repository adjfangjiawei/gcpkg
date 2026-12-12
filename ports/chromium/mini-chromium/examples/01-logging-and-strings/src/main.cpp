#include <cassert>
#include <iostream>
#include <string>

#include "base/files/file_path.h"
#include "base/logging.h"
#include "base/strings/string_number_conversions.h"
#include "base/strings/stringprintf.h"

int main() {
    std::string formatted = base::StringPrintf("mini-chromium:%d:%s", 42, "ok");
    assert(formatted == "mini-chromium:42:ok");

    int parsed = 0;
    assert(base::StringToInt("1337", &parsed));
    assert(parsed == 1337);

    base::FilePath p("/tmp/gcpkg");
    base::FilePath full = p.Append("mini_chromium");
    assert(full.value() == "/tmp/gcpkg/mini_chromium");

    std::cout << "mini-chromium OK msg=" << formatted << " parsed=" << parsed << "\n";
    return 0;
}
