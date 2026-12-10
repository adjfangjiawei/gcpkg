#include <LinearMath/btQuaternion.h>
#include <LinearMath/btTransform.h>
#include <LinearMath/btVector3.h>
#include <cassert>
#include <cmath>
#include <iostream>
int main() {
    btQuaternion q(btVector3(0, 0, 1), btRadians(90.0f));
    btTransform t(q, btVector3(10, 0, 0));
    btVector3 p = t * btVector3(1, 0, 0);
    assert(std::fabs(p.x() - 10.0f) < 1e-4f && std::fabs(p.y() - 1.0f) < 1e-4f);
    std::cout << "bullet-linearmath transformed=(" << p.x() << "," << p.y() << "," << p.z() << ")\n";
    return 0;
}
