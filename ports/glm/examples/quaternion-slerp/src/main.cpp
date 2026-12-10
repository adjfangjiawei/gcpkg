#include <glm/gtc/quaternion.hpp>
#include <glm/gtx/string_cast.hpp>
#include <cmath>
#include <iostream>

int main() {
    glm::quat q0 = glm::angleAxis(0.0f, glm::vec3(0, 0, 1));
    glm::quat q1 = glm::angleAxis(glm::radians(90.0f), glm::vec3(0, 0, 1));
    glm::quat mid = glm::slerp(q0, q1, 0.5f);
    glm::vec3 v = mid * glm::vec3(1, 0, 0);
    if (std::fabs(v.x - 0.70710678f) > 1e-4f) return 1;
    std::cout << "glm slerp OK: v=(" << v.x << ", " << v.y << ")\n";
    return 0;
}
