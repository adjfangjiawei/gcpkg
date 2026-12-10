#include <asmjit/x86.h>
#include <cassert>
#include <iostream>

using namespace asmjit;

int main() {
    JitRuntime rt;
    CodeHolder code;
    code.init(rt.environment(), rt.cpuFeatures());
    x86::Assembler a(&code);
    // System V AMD64 ABI: int add(int rdi, int rsi) -> eax
    a.mov(x86::eax, x86::edi);
    a.add(x86::eax, x86::esi);
    a.ret();

    using AddFn = int (*)(int, int);
    AddFn fn = nullptr;
    Error err = rt.add(&fn, &code);
    assert(err == kErrorOk && fn != nullptr);
    int res = fn(19, 23);
    assert(res == 42);
    std::cout << "asmjit JIT add(19, 23) = " << res << "\n";
    rt.release(fn);
    return 0;
}
