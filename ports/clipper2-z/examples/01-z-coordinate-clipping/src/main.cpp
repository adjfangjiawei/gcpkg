#include <cassert>
#include <clipper2/clipper.h>
#include <iostream>
using namespace Clipper2Lib;
int main() {
    Paths64 subj = { MakePathZ({0,0,1, 100,0,2, 100,100,3, 0,100,4}) };
    Paths64 clip = { MakePathZ({25,25,10, 75,25,20, 75,75,30, 25,75,40}) };
    Paths64 sol = Intersect(subj, clip, FillRule::NonZero);
    assert(!sol.empty() && Area(sol) > 2499.0);
    std::cout << "clipper2-z USINGZ intersection area=" << Area(sol) << "\n";
    return 0;
}
