#include <uni_algo/case.h>
#include <uni_algo/conv.h>
#include <cstdio>
#include <string>

int main() {
    std::string up = una::cases::to_uppercase_utf8("hello gcpkg");
    bool ok = una::is_valid_utf8(up);
    std::printf("uni-algo valid=%d upper=%s\n", ok ? 1 : 0, up.c_str());
    return (ok && up == "HELLO GCPKG") ? 0 : 1;
}
