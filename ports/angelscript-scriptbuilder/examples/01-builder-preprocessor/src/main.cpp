#include <angelscript.h>
#include <scriptbuilder.h>
#include <cassert>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    CScriptBuilder builder;
    assert(builder.StartNewModule(eng, "mod") >= 0);
    builder.DefineWord("USE_FAST");
    assert(builder.AddSectionFromMemory("mem",
        "#if USE_FAST\nint val() { return 99; }\n#else\nint val() { return 1; }\n#endif\n") >= 0);
    assert(builder.BuildModule() >= 0);
    asIScriptContext *ctx = eng->CreateContext();
    ctx->Prepare(builder.GetModule()->GetFunctionByDecl("int val()"));
    assert(ctx->Execute() == asEXECUTION_FINISHED);
    int v = static_cast<int>(ctx->GetReturnDWord());
    assert(v == 99);
    std::cout << "scriptbuilder #if USE_FAST val() = " << v << "\n";
    ctx->Release();
    eng->ShutDownAndRelease();
    return 0;
}
