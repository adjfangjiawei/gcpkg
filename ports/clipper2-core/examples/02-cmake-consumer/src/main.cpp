#include <clipper2/clipper.h>
#include <iostream>
int main() {
    auto p = Clipper2Lib::MakePath({0, 0, 10, 0, 10, 10, 0, 10});
    std::cout << "CMake clipper2-core area=" << Clipper2Lib::Area(p) << "\n";
    return 0;
}
