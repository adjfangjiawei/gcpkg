#include <angelscript.h>
#include <scriptbuilder.h>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    CScriptBuilder builder;
    builder.StartNewModule(eng, "m");
    builder.AddSectionFromMemory("s", "int f() { return 7; }");
    builder.BuildModule();
    std::cout << "CMake angelscript-scriptbuilder OK\n";
    eng->ShutDownAndRelease();
    return 0;
}
