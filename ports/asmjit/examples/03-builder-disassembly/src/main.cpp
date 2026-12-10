#include <asmjit/x86.h>
#include <cassert>
#include <iostream>

using namespace asmjit;

int main() {
    CodeHolder code;
    code.init(Environment::host());
    StringLogger logger;
    code.setLogger(&logger);
    x86::Builder b(&code);
    b.mov(x86::eax, 1337);
    b.ret();
    assert(b.finalize() == kErrorOk);
    assert(logger.content().size() > 0);
    std::cout << "asmjit Builder IR:\n" << logger.data();
    return 0;
}
