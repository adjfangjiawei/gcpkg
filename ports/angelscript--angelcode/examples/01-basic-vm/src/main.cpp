#include <angelscript.h>
#include <cassert>
#include <iostream>

int main() {
    asIScriptEngine *engine = asCreateScriptEngine();
    assert(engine != nullptr);
    asIScriptModule *mod = engine->GetModule("basic", asGM_ALWAYS_CREATE);
    int r = mod->AddScriptSection("calc", "int compute(int a, int b) { return a * 10 + b; }");
    assert(r >= 0);
    r = mod->Build();
    assert(r >= 0);

    asIScriptFunction *func = mod->GetFunctionByDecl("int compute(int, int)");
    assert(func != nullptr);
    asIScriptContext *ctx = engine->CreateContext();
    ctx->Prepare(func);
    ctx->SetArgDWord(0, 4);
    ctx->SetArgDWord(1, 2);
    r = ctx->Execute();
    assert(r == asEXECUTION_FINISHED);
    int result = static_cast<int>(ctx->GetReturnDWord());
    assert(result == 42);
    std::cout << "AngelScript compute(4, 2) = " << result << "\n";

    ctx->Release();
    engine->ShutDownAndRelease();
    return 0;
}
