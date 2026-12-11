#include <cassert>
#include <clipper2/clipper.h>
#include <iostream>
using namespace Clipper2Lib;
int main() {
    Paths64 subj = { MakePath({0, 0, 100, 0, 100, 100, 0, 100}) };
    Paths64 clip = { MakePath({50, 50, 150, 50, 150, 150, 50, 150}) };
    Paths64 sol = Intersect(subj, clip, FillRule::NonZero);
    double area = Area(sol);
    assert(area > 2499.0 && area < 2501.0);
    std::cout << "clipper2-core intersection area=" << area << "\n";
    return 0;
}
