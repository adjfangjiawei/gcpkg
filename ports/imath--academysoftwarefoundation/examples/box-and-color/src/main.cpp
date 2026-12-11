#include <Imath/ImathBox.h>
#include <Imath/ImathColor.h>
#include <iostream>

int main() {
    Imath::Box3f box(Imath::V3f(0,0,0), Imath::V3f(10,20,30));
    Imath::Color3f c(0.25f, 0.5f, 0.75f);
    if (!box.intersects(Imath::V3f(5,5,5))) return 1;
    std::cout << "Imath Box+Color OK: size=" << box.size() << " c=" << c << "\n";
    return 0;
}
