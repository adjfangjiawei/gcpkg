#include <box2d/box2d.h>
#include <stdio.h>
int main(void) {
    b2Version v = b2GetVersion();
    printf("CMake Box2D %d.%d.%d\n", v.major, v.minor, v.revision);
    return 0;
}
