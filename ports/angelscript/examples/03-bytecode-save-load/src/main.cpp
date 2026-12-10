#include <angelscript.h>
#include <cassert>
#include <cstring>
#include <iostream>
#include <vector>

class MemStream : public asIBinaryStream {
public:
    std::vector<asBYTE> buf;
    size_t pos = 0;
    int Write(const void *ptr, asUINT size) override {
        const auto *p = static_cast<const asBYTE *>(ptr);
        buf.insert(buf.end(), p, p + size);
        return 0;
    }
    int Read(void *ptr, asUINT size) override {
        if (pos + size > buf.size()) return -1;
        std::memcpy(ptr, buf.data() + pos, size);
        pos += size;
        return 0;
    }
};

int main() {
    MemStream stream;
    {
        asIScriptEngine *eng = asCreateScriptEngine();
        asIScriptModule *mod = eng->GetModule("m", asGM_ALWAYS_CREATE);
        mod->AddScriptSection("s", "int fib(int n) { return n <= 1 ? n : fib(n-1) + fib(n-2); }");
        assert(mod->Build() >= 0);
        assert(mod->SaveByteCode(&stream) >= 0);
        eng->ShutDownAndRelease();
    }
    {
        asIScriptEngine *eng = asCreateScriptEngine();
        asIScriptModule *mod = eng->GetModule("m", asGM_ALWAYS_CREATE);
        assert(mod->LoadByteCode(&stream) >= 0);
        asIScriptContext *ctx = eng->CreateContext();
        ctx->Prepare(mod->GetFunctionByDecl("int fib(int)"));
        ctx->SetArgDWord(0, 10);
        assert(ctx->Execute() == asEXECUTION_FINISHED);
        int val = static_cast<int>(ctx->GetReturnDWord());
        assert(val == 55);
        std::cout << "Bytecode-reloaded fib(10) = " << val << " (bytes=" << stream.buf.size() << ")\n";
        ctx->Release();
        eng->ShutDownAndRelease();
    }
    return 0;
}
