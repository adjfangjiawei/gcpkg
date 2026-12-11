#include <angelscript.h>
#include <scriptmath.h>
#include <cassert>
#include <cmath>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterScriptMath(eng);
    asIScriptModule *mod = eng->GetModule("m", asGM_ALWAYS_CREATE);
    mod->AddScriptSection("s", "float hyp(float a, float b) { return sqrt(a*a + b*b); }");
    assert(mod->Build() >= 0);
    asIScriptContext *ctx = eng->CreateContext();
    ctx->Prepare(mod->GetFunctionByDecl("float hyp(float, float)"));
    ctx->SetArgFloat(0, 3.0f);
    ctx->SetArgFloat(1, 4.0f);
    assert(ctx->Execute() == asEXECUTION_FINISHED);
    float h = ctx->GetReturnFloat();
    assert(std::fabs(h - 5.0f) < 1e-4f);
    std::cout << "scriptmath hyp(3, 4) = " << h << "\n";
    ctx->Release();
    eng->ShutDownAndRelease();
    return 0;
}
