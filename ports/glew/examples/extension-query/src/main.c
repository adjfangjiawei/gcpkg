#include <GL/glew.h>
#include <stdio.h>

int main(void) {
    GLboolean supported = glewIsSupported("GL_VERSION_1_1");
    printf("glew headless query OK: ver=%s gl11=%d\n",
           (const char *)glewGetString(GLEW_VERSION), (int)supported);
    return 0;
}
