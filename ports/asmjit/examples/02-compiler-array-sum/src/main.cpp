#include <asmjit/x86.h>
#include <cassert>
#include <iostream>

using namespace asmjit;

int main() {
    JitRuntime rt;
    CodeHolder code;
    code.init(rt.environment(), rt.cpuFeatures());
    x86::Compiler cc(&code);

    FuncNode *func = cc.addFunc(FuncSignature::build<int, const int *, int>());
    x86::Gp ptr = cc.newIntPtr("ptr");
    x86::Gp cnt = cc.newInt32("cnt");
    x86::Gp sum = cc.newInt32("sum");
    func->setArg(0, ptr);
    func->setArg(1, cnt);

    cc.xor_(sum, sum);
    Label loop = cc.newLabel();
    Label done = cc.newLabel();
    cc.bind(loop);
    cc.test(cnt, cnt);
    cc.jz(done);
    cc.add(sum, x86::dword_ptr(ptr));
    cc.add(ptr, 4);
    cc.dec(cnt);
    cc.jmp(loop);
    cc.bind(done);
    cc.ret(sum);
    cc.endFunc();
    assert(cc.finalize() == kErrorOk);

    using SumFn = int (*)(const int *, int);
    SumFn fn = nullptr;
    assert(rt.add(&fn, &code) == kErrorOk);
    int arr[] = {10, 20, 5, 7};
    int res = fn(arr, 4);
    assert(res == 42);
    std::cout << "asmjit Compiler sum([10,20,5,7]) = " << res << "\n";
    rt.release(fn);
    return 0;
}
