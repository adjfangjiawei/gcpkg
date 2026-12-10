#include <glm/glm.hpp>
#include <iostream>
int main() {
    float d = glm::dot(glm::vec3(1,2,3), glm::vec3(4,5,6));
    if (d != 32.0f) return 1;
    std::cout << "glm CMake consumer OK: dot=" << d << "\n";
    return 0;
}
