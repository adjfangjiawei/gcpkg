#include <angelscript.h>
#include <scriptarray.h>
#include <scriptdictionary.h>
#include <scriptstdstring.h>
#include <cassert>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterStdString(eng);
    RegisterScriptArray(eng, true);
    RegisterScriptDictionary(eng);
    asIScriptModule *mod = eng->GetModule("m", asGM_ALWAYS_CREATE);
    mod->AddScriptSection("s",
        "int lookup() { dictionary d = {{'a', 10}, {'b', 32}}; return int(d['a']) + int(d['b']); }");
    assert(mod->Build() >= 0);
    asIScriptContext *ctx = eng->CreateContext();
    ctx->Prepare(mod->GetFunctionByDecl("int lookup()"));
    assert(ctx->Execute() == asEXECUTION_FINISHED);
    int res = static_cast<int>(ctx->GetReturnDWord());
    assert(res == 42);
    std::cout << "scriptdictionary lookup = " << res << "\n";
    ctx->Release();
    eng->ShutDownAndRelease();
    return 0;
}
