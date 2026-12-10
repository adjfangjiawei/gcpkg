#include <GL/glew.h>
#include <stdio.h>

int main(void) {
    const GLubyte *ver = glewGetString(GLEW_VERSION);
    const GLubyte *err = glewGetErrorString(GLEW_OK);
    if (!ver || !err) return 1;
    printf("glew OK: version=%s ok_str=%s\n", (const char *)ver, (const char *)err);
    return 0;
}
