#include <angelscript.h>
#include <scriptarray.h>
#include <scriptbuilder.h>
#include <scriptdictionary.h>
#include <scripthelper.h>
#include <scriptmath.h>
#include <scriptstdstring.h>
#include <cassert>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterStdString(eng);
    RegisterScriptArray(eng, true);
    RegisterScriptDictionary(eng);
    RegisterScriptMath(eng);

    CScriptBuilder b;
    assert(b.StartNewModule(eng, "suite") >= 0);
    assert(b.AddSectionFromMemory("main.as",
        "int score() { dictionary d = {{'n', 16}}; array<int> a = {int(sqrt(float(int(d['n'])))), 38}; return a[0] + a[1]; }") >= 0);
    assert(b.BuildModule() >= 0);
    asIScriptContext *ctx = eng->CreateContext();
    ctx->Prepare(b.GetModule()->GetFunctionByDecl("int score()"));
    assert(ctx->Execute() == asEXECUTION_FINISHED);
    int res = static_cast<int>(ctx->GetReturnDWord());
    assert(res == 42);
    std::cout << "angelscript-suite composed result = " << res << "\n";
    ctx->Release();
    eng->ShutDownAndRelease();
    return 0;
}
