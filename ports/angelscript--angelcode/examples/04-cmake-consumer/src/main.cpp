#include <angelscript.h>
#include <cassert>
#include <iostream>

int main() {
    asIScriptEngine *eng = asCreateScriptEngine();
    assert(eng != nullptr);
    std::cout << "CMake AngelScript library version: " << asGetLibraryVersion() << "\n";
    eng->ShutDownAndRelease();
    return 0;
}
