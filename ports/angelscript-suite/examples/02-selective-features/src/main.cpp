#include <angelscript.h>
#include <scriptmath.h>
#include <scriptstdstring.h>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    RegisterStdString(eng);
    RegisterScriptMath(eng);
    std::cout << "angelscript-suite selective [stdstring,math] OK\n";
    eng->ShutDownAndRelease();
    return 0;
}
