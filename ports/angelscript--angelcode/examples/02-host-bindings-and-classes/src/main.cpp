#include <angelscript.h>
#include <cassert>
#include <iostream>

struct Vec2 { int x; int y; };
static int g_calls = 0;
static int host_dot(int ax, int ay, int bx, int by) {
    ++g_calls;
    return ax * bx + ay * by;
}
static void msg_cb(const asSMessageInfo *msg, void *) {
    std::cerr << "[" << msg->section << ":" << msg->row << "] " << msg->message << "\n";
}

int main() {
    asIScriptEngine *engine = asCreateScriptEngine();
    engine->SetMessageCallback(asFUNCTION(msg_cb), nullptr, asCALL_CDECL);
    int r = engine->RegisterGlobalFunction("int host_dot(int, int, int, int)", asFUNCTION(host_dot), asCALL_CDECL);
    assert(r >= 0);

    asIScriptModule *mod = engine->GetModule("app", asGM_ALWAYS_CREATE);
    mod->AddScriptSection("s",
        "class Point { int x; int y; Point(int a, int b) { x = a; y = b; } } "
        "int run() { Point p(3, 4); return host_dot(p.x, p.y, p.x, p.y); }");
    assert(mod->Build() >= 0);

    asIScriptContext *ctx = engine->CreateContext();
    ctx->Prepare(mod->GetFunctionByDecl("int run()"));
    assert(ctx->Execute() == asEXECUTION_FINISHED);
    int out = static_cast<int>(ctx->GetReturnDWord());
    assert(out == 25 && g_calls == 1);
    std::cout << "Host binding dot product = " << out << "\n";
    ctx->Release();
    engine->ShutDownAndRelease();
    return 0;
}
