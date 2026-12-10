#include <angelscript.h>
#include <scriptarray.h>
#include <cassert>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterScriptArray(eng, true);
    asIScriptModule *mod = eng->GetModule("m", asGM_ALWAYS_CREATE);
    mod->AddScriptSection("s",
        "int sum_sorted() { array<int> a = {5, 1, 4, 2, 3}; a.sortAsc(); "
        "int s = 0; for (uint i = 0; i < a.length(); i++) s += a[i]; return s; }");
    assert(mod->Build() >= 0);
    asIScriptContext *ctx = eng->CreateContext();
    ctx->Prepare(mod->GetFunctionByDecl("int sum_sorted()"));
    assert(ctx->Execute() == asEXECUTION_FINISHED);
    int res = static_cast<int>(ctx->GetReturnDWord());
    assert(res == 15);
    std::cout << "scriptarray sum_sorted = " << res << "\n";
    ctx->Release();
    eng->ShutDownAndRelease();
    return 0;
}
