#include <GLFW/glfw3.h>
#include <stdio.h>

int main(void) {
    int maj = 0, min = 0, rev = 0;
    glfwGetVersion(&maj, &min, &rev);
    glfwInitHint(GLFW_PLATFORM, GLFW_PLATFORM_NULL);
    if (!glfwInit()) return 1;
    double t = glfwGetTime();
    glfwTerminate();
    printf("glfw OK: version=%d.%d.%d (%s) time=%.4f\n",
           maj, min, rev, glfwGetVersionString(), t);
    return 0;
}
