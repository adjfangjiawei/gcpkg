#include <angelscript.h>
#include <scriptmath.h>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterScriptMath(eng);
    std::cout << "CMake angelscript-scriptmath registered OK\n";
    eng->ShutDownAndRelease();
    return 0;
}
