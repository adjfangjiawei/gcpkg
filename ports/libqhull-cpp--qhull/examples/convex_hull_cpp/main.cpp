#include <libqhullcpp/Qhull.h>
#include <iostream>
#include <vector>

int main() {
    std::vector<double> pts = {
        0.0, 0.0, 0.0,
        1.0, 0.0, 0.0,
        0.0, 1.0, 0.0,
        0.0, 0.0, 1.0
    };
    orgQhull::Qhull q("", 3, 4, pts.data(), "FA");
    std::cout << "libqhull-cpp facets=" << q.facetCount() << " vol=" << q.volume() << "\n";
    return (q.facetCount() == 4 && q.volume() > 0.16) ? 0 : 1;
}
