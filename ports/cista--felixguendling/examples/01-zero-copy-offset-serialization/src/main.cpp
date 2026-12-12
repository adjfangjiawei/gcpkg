#include <cassert>
#include <cista/serialization.h>
#include <iostream>

namespace data = cista::offset;

struct Graph {
    int id;
    data::string name;
    data::vector<int> edges;
};

int main() {
    Graph g{7, data::string{"gcpkg"}, data::vector<int>{1, 2, 3}};
    auto buf = cista::serialize(g);
    auto *d = cista::deserialize<Graph>(buf);
    assert(d != nullptr && d->id == 7 && d->name == "gcpkg" && d->edges.size() == 3);
    std::cout << "cista zero-copy serialized " << buf.size() << " B name=" << d->name.view() << "\n";
    return 0;
}
