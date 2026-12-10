#include <angelscript.h>
#include <scripthelper.h>
#include <cassert>
#include <iostream>

static int g_val = 0;
static void set_val(int v) { g_val = v; }

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    assert(eng->RegisterGlobalFunction("void set_val(int)", asFUNCTION(set_val), asCALL_CDECL) >= 0);
    int r = ExecuteString(eng, "set_val(6 * 7);");
    assert(r == asEXECUTION_FINISHED && g_val == 42);
    std::cout << "scripthelper ExecuteString g_val = " << g_val << "\n";
    eng->ShutDownAndRelease();
    return 0;
}
