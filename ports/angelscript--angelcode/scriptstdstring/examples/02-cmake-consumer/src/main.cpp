#include <angelscript.h>
#include <scriptstdstring.h>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterStdString(eng);
    std::cout << "CMake angelscript-scriptstdstring registered OK\n";
    eng->ShutDownAndRelease();
    return 0;
}
