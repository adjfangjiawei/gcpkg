#include <cassert>
#include <clipper2/clipper.h>
#include <iostream>
using namespace Clipper2Lib;
int main() {
    Paths64 sq = { MakePath({0, 0, 10, 0, 10, 10, 0, 10}) };
    Paths64 out = InflatePaths(sq, 5.0, JoinType::Miter, EndType::Polygon);
    assert(Area(out) > 399.0);
    std::cout << "clipper2 inflated area=" << Area(out) << "\n";
    return 0;
}
