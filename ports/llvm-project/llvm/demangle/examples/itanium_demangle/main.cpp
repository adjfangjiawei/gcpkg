#include <llvm/Demangle/Demangle.h>
#include <cassert>
#include <cstdio>
#include <string>

int main() {
    std::string out = llvm::demangle("_ZN4llvm9StringRefC1EPKc");
    std::printf("demangled: %s\n", out.c_str());
    assert(out.find("llvm::StringRef") != std::string::npos);
    assert(out.find("char const*") != std::string::npos);
    return 0;
}
