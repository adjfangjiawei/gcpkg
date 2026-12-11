#include <angelscript.h>
#include <scriptstdstring.h>
#include <cassert>
#include <iostream>
#include <string>

static std::string g_msg;
static void capture(const std::string &s) { g_msg = s; }

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterStdString(eng);
    assert(eng->RegisterGlobalFunction("void capture(const string &in)", asFUNCTION(capture), asCALL_CDECL) >= 0);
    asIScriptModule *mod = eng->GetModule("m", asGM_ALWAYS_CREATE);
    mod->AddScriptSection("s", "void main() { string s = \"hello \" + \"angelscript\"; capture(s); }");
    assert(mod->Build() >= 0);
    asIScriptContext *ctx = eng->CreateContext();
    ctx->Prepare(mod->GetFunctionByDecl("void main()"));
    assert(ctx->Execute() == asEXECUTION_FINISHED);
    assert(g_msg == "hello angelscript");
    std::cout << "scriptstdstring: " << g_msg << "\n";
    ctx->Release();
    eng->ShutDownAndRelease();
    return 0;
}
