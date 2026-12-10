#include <angelscript.h>
#include <scriptarray.h>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterScriptArray(eng, true);
    std::cout << "CMake angelscript-scriptarray registered OK\n";
    eng->ShutDownAndRelease();
    return 0;
}
