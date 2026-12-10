#include <glm/glm.hpp>
#include <glm/gtc/matrix_transform.hpp>
#include <cmath>
#include <iostream>

int main() {
    glm::mat4 m = glm::translate(glm::mat4(1.0f), glm::vec3(10.0f, 20.0f, 30.0f));
    glm::vec4 p = m * glm::vec4(1.0f, 2.0f, 3.0f, 1.0f);
    if (std::fabs(p.x - 11.0f) > 1e-5f || std::fabs(p.y - 22.0f) > 1e-5f) return 1;
    std::cout << "glm transform OK: (" << p.x << ", " << p.y << ", " << p.z << ")\n";
    return 0;
}
