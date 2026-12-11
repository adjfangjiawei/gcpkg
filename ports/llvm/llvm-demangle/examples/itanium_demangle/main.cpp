#include <llvm/Demangle/Demangle.h>
#include <cstdio>
#include <string>

int main() {
    std::string out = llvm::demangle("_ZN4llvm8demangleENSt7__cxx1112basic_stringIcSt11char_traitsIcESaIcEEE");
    std::printf("demangled: %s\n", out.c_str());
    return out.find("llvm::demangle") != std::string::npos ? 0 : 1;
}
