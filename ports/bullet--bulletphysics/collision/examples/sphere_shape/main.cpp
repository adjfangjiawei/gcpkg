#include <btBulletCollisionCommon.h>
#include <iostream>

int main() {
    btDefaultCollisionConfiguration cfg;
    btCollisionDispatcher disp(&cfg);
    btSphereShape sphere(btScalar(2.5));
    std::cout << "bullet-collision radius=" << sphere.getRadius() << "\n";
    return (sphere.getRadius() > 2.4f) ? 0 : 1;
}
