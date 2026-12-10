#include <Bullet3Common/b3AlignedObjectArray.h>
#include <Bullet3Common/b3Vector3.h>
#include <cassert>
#include <iostream>
int main() {
    b3AlignedObjectArray<b3Vector3> pts;
    pts.push_back(b3MakeVector3(1.0f, 2.0f, 3.0f));
    pts.push_back(b3MakeVector3(4.0f, 5.0f, 6.0f));
    float d = b3Dot3F4(pts[0], pts[1]);
    assert(d > 31.9f && d < 32.1f);
    std::cout << "bullet-3common dot=" << d << " count=" << pts.size() << "\n";
    return 0;
}
