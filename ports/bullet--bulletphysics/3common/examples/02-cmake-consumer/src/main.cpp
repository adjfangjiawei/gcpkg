#include <Bullet3Common/b3Vector3.h>
#include <iostream>
int main() {
    b3Vector3 v = b3MakeVector3(3.0f, 4.0f, 0.0f);
    std::cout << "CMake bullet-3common len=" << v.length() << "\n";
    return 0;
}
