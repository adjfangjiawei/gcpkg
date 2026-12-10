#include <asmjit/x86.h>
#include <iostream>

int main() {
    asmjit::JitRuntime rt;
    std::cout << "CMake shared asmjit arch=" << int(rt.arch()) << "\n";
    return 0;
}
