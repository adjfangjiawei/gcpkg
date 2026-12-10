#include <GLFW/glfw3.h>
#include <stdio.h>

int main(void) {
    glfwInitHint(GLFW_PLATFORM, GLFW_PLATFORM_NULL);
    if (!glfwInit()) return 1;
    glfwWindowHint(GLFW_CLIENT_API, GLFW_NO_API);
    GLFWwindow *w = glfwCreateWindow(640, 480, "gcpkg-glfw", NULL, NULL);
    if (!w) { glfwTerminate(); return 2; }
    int width = 0, height = 0;
    glfwGetWindowSize(w, &width, &height);
    glfwDestroyWindow(w);
    glfwTerminate();
    if (width != 640 || height != 480) return 3;
    printf("glfw headless window OK: %dx%d\n", width, height);
    return 0;
}
