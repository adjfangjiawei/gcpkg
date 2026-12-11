#include <libqhullcpp/Qhull.h>
#include <iostream>
#include <vector>

int main() {
    std::vector<double> pts = {
        0.0, 0.0,
        2.0, 0.0,
        2.0, 2.0,
        0.0, 2.0,
        1.0, 1.0
    };
    orgQhull::Qhull q("", 2, 5, pts.data(), "FA");
    std::cout << "qhull umbrella area=" << q.volume() << " facets=" << q.facetCount() << "\n";
    return (q.facetCount() == 4) ? 0 : 1;
}
