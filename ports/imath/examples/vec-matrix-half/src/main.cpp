#include <Imath/ImathMatrix.h>
#include <Imath/ImathVec.h>
#include <Imath/half.h>
#include <cmath>
#include <iostream>

int main() {
    Imath::V3f v(1.0f, 2.0f, 3.0f);
    Imath::M44f m;
    m.setTranslation(Imath::V3f(10.0f, 0.0f, 0.0f));
    Imath::V3f out = v * m;
    half h(3.5f);
    if (std::fabs(out.x - 11.0f) > 1e-5f || float(h) != 3.5f) return 1;
    std::cout << "Imath OK: v=" << out << " half=" << float(h) << "\n";
    return 0;
}
