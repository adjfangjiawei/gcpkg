#include <angelscript.h>
#include <scripthelper.h>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    ExecuteString(eng, "int x = 1 + 2;");
    std::cout << "CMake angelscript-scripthelper OK\n";
    eng->ShutDownAndRelease();
    return 0;
}
