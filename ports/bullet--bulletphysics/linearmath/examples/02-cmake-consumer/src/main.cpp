#include <LinearMath/btVector3.h>
#include <iostream>
int main() {
    btVector3 a(1, 0, 0), b(0, 1, 0);
    btVector3 c = a.cross(b);
    std::cout << "CMake bullet-linearmath cross.z=" << c.z() << "\n";
    return 0;
}
