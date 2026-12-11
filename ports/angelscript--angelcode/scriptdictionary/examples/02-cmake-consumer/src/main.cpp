#include <angelscript.h>
#include <scriptarray.h>
#include <scriptdictionary.h>
#include <scriptstdstring.h>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterStdString(eng);
    RegisterScriptArray(eng, true);
    RegisterScriptDictionary(eng);
    std::cout << "CMake angelscript-scriptdictionary registered OK\n";
    eng->ShutDownAndRelease();
    return 0;
}
